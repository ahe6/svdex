# frozen_string_literal: true
module DiscourseSvdex
  # Native discovery query/serializer extensions. Registration stays ordered;
  # filtering remains server-side and always builds on Guardian's secured scope.
  module TopicDiscovery
    # Existing listings predate the instrument field. Match the listing form's
    # inference order, with an explicitly saved instrument taking precedence.
    def self.by_security(topics, instrument)
      fields = %w[instrument_type strike_price expiration valuation_cap conversion_discount interest_rate post_money_valuation_usd]
      facts = TopicCustomField.where("topic_custom_fields.topic_id = topics.id")
        .where(name: fields.map { |field| "svdex_#{field}" })
        .select(fields.map { |field| "MAX(NULLIF(value, '')) FILTER (WHERE name = 'svdex_#{field}') AS #{field}" })
      classification = <<~'SQL'
        CASE
          WHEN security.instrument_type IN (:supported) THEN security.instrument_type
          WHEN topics.title ~* '\m(warrants?)\M' THEN 'warrant'
          WHEN topics.title ~* '\mconvertible\s+note\M' THEN 'convertible_note'
          WHEN topics.title ~* '\mSAFE\M' THEN 'safe'
          WHEN topics.title ~* '\m(bond|debt|loan)\M' THEN 'debt'
          WHEN topics.title ~* '\m(shares?|equity|preferred)\M' THEN 'equity'
          WHEN security.strike_price IS NOT NULL OR security.expiration IS NOT NULL THEN 'warrant'
          WHEN security.valuation_cap IS NOT NULL AND security.interest_rate IS NOT NULL THEN 'convertible_note'
          WHEN security.valuation_cap IS NOT NULL THEN 'safe'
          WHEN security.post_money_valuation_usd IS NOT NULL THEN 'equity'
          WHEN security.interest_rate IS NOT NULL THEN 'debt'
          WHEN security.conversion_discount IS NOT NULL THEN 'other'
        END
      SQL
      topics.joins("LEFT JOIN LATERAL (#{facts.to_sql}) security ON TRUE")
        .where("(#{classification}) = :instrument", instrument: instrument, supported: DiscourseSvdex::INSTRUMENT_TYPES)
    end

    OFFERING_VALUATION_SQL = "CASE WHEN value ~ '^[0-9]+$' THEN value::numeric ELSE NULL END"

    def self.disclosed_valuations
      TopicCustomField.where(name: DiscourseSvdex::VALUATION_FIELD).where("#{OFFERING_VALUATION_SQL} > 0")
    end

    def self.followed_entity_tags(guardian)
      return Tag.none unless guardian.user
      groups = TagGroup.where(name: %w[Companies Funds People])
      subscriptions = TagUser.where(user_id: guardian.user.id, notification_level: TagUser.notification_levels.values_at(:watching, :watching_first_post))
      DiscourseTagging.visible_tags(guardian)
        .where(id: TagGroupMembership.where(tag_group_id: groups.select(:id)).select(:tag_id))
        .where(id: subscriptions.select(:tag_id))
    end

    def self.following(topics, guardian)
      return topics.none unless guardian.user
      tags = followed_entity_tags(guardian)
      tagged = topics.where(id: TopicTag.where(tag_id: tags.select(:id)).select(:topic_id))
      tag_values = tags.select(Arel.sql("tags.id::text"))
      accounts = UserCustomField.where(name: CompanyDirectory::FIELDS.fetch("company_tag_id"), value: tag_values)
      targets = TopicCustomField.where(name: MarketTopicsController::TARGET_FIELD)
      linked = targets.where(value: accounts.select(Arel.sql("'account-' || user_id")))
      if defined?(Prototypes::CompanyProfileRecord) && Prototypes::CompanyProfileRecord.table_exists?
        profiles = Prototypes::CompanyProfileRecord.where(kind: %w[companies funds], listed: true)
          .where("facts ->> 'company_tag_id' IN (?)", tag_values)
        linked = linked.or(targets.where(value: profiles.select(Arel.sql("'profile-' || id"))))
      end
      tagged.or(topics.where(id: linked.select(:topic_id)))
    end

    def self.fund_tags(guardian, affiliation: nil, manager_id: nil)
      CompanyDirectory.validate_fund_filters!(affiliation, manager_id)
      ids = if defined?(Prototypes::CompanyProfileRecord) && Prototypes::CompanyProfileRecord.table_exists?
        profiles = Prototypes::CompanyProfileRecord.where(kind: "funds", listed: true)
        profiles = profiles.where("facts @> ?::jsonb", { svdex_affiliated: true }.to_json) if affiliation.present?
        if manager_id.present?
          profiles = profiles.where(id: Prototypes::CompanyProfiles.managed_funds(manager_id, guardian).reorder(nil).select(:id))
        end
        profiles.pluck(Arel.sql("facts ->> 'company_tag_id'"))
      else
        accounts = CompanyDirectory.fund_accounts(guardian)
        if affiliation.present?
          affiliated = UserCustomField.where(name: CompanyDirectory::FIELDS.fetch("svdex_affiliated"), value: "t")
          accounts = accounts.where(id: affiliated.select(:user_id))
        end
        if manager_id.present?
          accounts = accounts.where(id: CompanyDirectory.managed_fund_account_ids(manager_id, guardian))
        end
        UserCustomField.where(name: CompanyDirectory::FIELDS.fetch("company_tag_id"), user_id: accounts.select(:id)).pluck(:value)
      end
      DiscourseTagging.visible_tags(guardian).where(id: ids.compact)
    end

    # Run after the feed modifiers so the total includes the native Events date filter.
    def self.install_catalog_counts!(plugin)
      plugin.register_modifier(:topic_query_create_list_topics) do |topics, options, query|
        category_id = query.options.merge(options)[:category_id]
        field = catalog_count_field(category_id)
        next topics unless field

        # Count the secured relation before pagination and pin promotion.
        matching = topics.except(:limit, :offset, :order).reselect("topics.id").distinct
        if DiscourseSvdex.offering_category?(category_id)
          matching = matching.where(topics: { closed: false, archived: false })
        end
        total = Topic.unscoped.from(matching, :svdex_matching_topics).count
        topics = topics.select("topics.*") if topics.select_values.empty?
        topics.select("#{Integer(total)} AS #{field}")
      end

      %i[svdex_offering_count svdex_catalog_count].each do |field|
        plugin.add_to_serializer(:topic_list, field, include_condition: -> {
          TopicDiscovery.catalog_count_field(object.category&.id) == field
        }) { object.topics.first&.attributes&.fetch(field.to_s, 0).to_i }
      end
    end

    def self.catalog_count_field(id)
      return :svdex_offering_count if DiscourseSvdex.offering_category?(id)
      if id.to_i.positive? && id.to_i == SiteSetting.svdex_events_category_id.to_i
        :svdex_catalog_count
      end
    end

    def self.install!(plugin)
      plugin.instance_eval do
      add_to_serializer(:topic_list, :svdex_has_private_offering_preview, include_condition: -> {
        object.filter.to_s == "latest" && object.category.nil? && object.tags.blank? &&
          DealVisibility.has_listing_preview?(scope)
      }) { true }

      # Select Feed views before pagination. Scoped category and standalone tag lists remain native.
      register_modifier(:topic_query_create_list_topics) do |topics, options, query|
        opts = query.options.merge(options)
        if opts[:svdex_type] == "fund" && DiscourseSvdex.offering_category?(opts[:category_id] || opts[:category])
          tags = TopicDiscovery.fund_tags(query.guardian, affiliation: opts[:svdex_affiliation], manager_id: opts[:svdex_manager])
          topics = topics.where(id: TopicTag.where(tag_id: tags.select(:id)).select(:topic_id))
        end
        if opts[:order] == "svdex_offering_valuation" && DiscourseSvdex.offering_category?(opts[:category_id])
          valuation = TopicDiscovery.disclosed_valuations.where("topic_custom_fields.topic_id = topics.id")
            .select("MAX(#{TopicDiscovery::OFFERING_VALUATION_SQL}) AS amount")
          direction = opts[:ascending].to_s == "true" ? "ASC" : "DESC"
          next topics.joins("LEFT JOIN LATERAL (#{valuation.to_sql}) svdex_offering_sort ON TRUE")
            .reorder(Arel.sql("svdex_offering_sort.amount #{direction} NULLS LAST, topics.created_at DESC, topics.id DESC"))
        end
        scoped = %i[category category_id tag_id username group_name topic_ids].any? { |key| opts[key].present? }
        next topics unless opts[:filter].to_s == "latest" && !scoped
        feedback_id = SiteSetting.svdex_help_category_id.to_i
        feedback_id = SiteSetting.meta_category_id.to_i unless feedback_id.positive?
        topics = topics.where.not(id: Category.where.not(topic_id: nil).select(:topic_id))
        topics = case opts[:svdex_topics].to_s
        when "feedback"
          topics.where(category_id: feedback_id)
        when "following"
          TopicDiscovery.following(topics.where.not(category_id: feedback_id), query.guardian)
        else
          topics.where.not(category_id: feedback_id)
        end
        options[:order] = "created"
        topics.reorder(created_at: :desc, id: :desc)
      end

      # Tagged Feed links use the same secured query.
      TopicQuery.add_custom_filter(:svdex_topics) { |results, _query| results }
      TopicQuery.add_custom_filter(:svdex_type) { |results, _query| results }
      TopicQuery.add_custom_filter(:svdex_affiliation) { |results, _query| results }
      TopicQuery.add_custom_filter(:svdex_manager) { |results, _query| results }

      TopicQuery.add_custom_filter(:svdex_listing_rows) do |results, query|
        if DiscourseSvdex.offering_category?(query.options[:category_id])
          description_ids = Category.where(id: DiscourseSvdex.offering_category_ids).where.not(topic_id: nil).pluck(:topic_id)
          results.where.not(id: description_ids)
        else
          results
        end
      end

      TopicQuery.add_custom_filter(:svdex_active) do |results, query|
        query.options[:svdex_active].to_s == "1" ? results.where(closed: false, archived: false) : results
      end

      TopicQuery.add_custom_filter(:svdex_company) do |results, query|
        value = query.options[:svdex_company]
        if value.present? && DiscourseSvdex.offering_category?(query.options[:category_id])
          raise Discourse::InvalidParameters.new(:svdex_company) unless value.is_a?(String) && value.length <= 120
          company = value.strip.split(" — ", 2).first
          results.where("(#{DiscourseSvdex::COMPANY_NAME_SQL} ILIKE :company OR topics.title ILIKE :offering)",
            company: "%#{ActiveRecord::Base.sanitize_sql_like(company)}%",
            offering: "%#{ActiveRecord::Base.sanitize_sql_like(value.strip)}%")
        else
          results
        end
      end

      TopicQuery.add_custom_filter(:svdex_security) do |results, query|
        instrument = query.options[:svdex_security]
        if instrument.present? && DiscourseSvdex.offering_category?(query.options[:category_id])
          raise Discourse::InvalidParameters.new(:svdex_security) unless DiscourseSvdex::INSTRUMENT_TYPES.include?(instrument)
          TopicDiscovery.by_security(results, instrument)
        else
          results
        end
      end

      TopicQuery.add_custom_filter(:svdex_exemption) do |results, query|
        exemption = query.options[:svdex_exemption]
        if exemption.present? && DiscourseSvdex.offering_category?(query.options[:category_id])
          raise Discourse::InvalidParameters.new(:svdex_exemption) unless %w[506b 506c].include?(exemption)
          matching = TopicTag.joins(:tag).where(tags: { name: exemption }).select(:topic_id)
          results.where(id: matching)
        else
          results
        end
      end

      TopicQuery.add_custom_filter(:svdex_valuation) do |results, query|
        value = query.options[:svdex_valuation]
        if value.present? && DiscourseSvdex.offering_category?(query.options[:category_id])
          ranges = { "under-10m" => [1, 10_000_000], "10m-50m" => [10_000_000, 50_000_000],
                     "50m-250m" => [50_000_000, 250_000_000], "250m-plus" => [250_000_000, nil] }
          raise Discourse::InvalidParameters.new(:svdex_valuation) unless ranges.key?(value) || value == "undisclosed"
          amount = TopicDiscovery::OFFERING_VALUATION_SQL
          known = TopicDiscovery.disclosed_valuations
          if value == "undisclosed"
            results.where.not(id: known.select(:topic_id))
          else
            lower, upper = ranges.fetch(value)
            matching = known.where("#{amount} >= ?", lower)
            matching = matching.where("#{amount} < ?", upper) if upper
            results.where(id: matching.select(:topic_id))
          end
        else
          results
        end
      end
      end
    end
  end
end
