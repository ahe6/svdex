# frozen_string_literal: true

module DiscourseSvdex
  class CompanyMarket
    def self.rank(record)
      return 4 if record[:open_offerings].to_i.positive?

      buy = record[:interest_totals]["buy"].to_i.positive?
      sell = record[:interest_totals]["sell"].to_i.positive?
      return buy ? 3 : 2 if sell

      buy ? 1 : 0
    end

    def initialize(guardian)
      @guardian = guardian
    end

    def profiles(records)
      targets = records.to_h { |record| [record.id, record.facts["company_tag_id"]] }
      summarize("profile", targets)
    end

    def accounts(ids)
      tags = User.custom_fields_for_ids(ids, [CompanyDirectory::FIELDS.fetch("company_tag_id")])
      summarize("account", ids.to_h { |id| [id, tags.dig(id, CompanyDirectory::FIELDS.fetch("company_tag_id"))&.to_i] })
    end

    def interest_signals(targets, topics: nil)
      unless topics
        topics = MarketTopicsController.open_topics(@guardian, targets).includes(:tags).to_a
        Topic.preload_custom_fields(topics, [MarketTopicsController::TARGET_FIELD, MarketTopicsController::TERMS_FIELD])
      end

      public_rows = {}
      excluded_authors = Hash.new { |hash, key| hash[key] = Set.new }
      topics.each do |topic|
        side = MarketTopicsController.side(topic)
        next unless side

        target = topic.custom_fields[MarketTopicsController::TARGET_FIELD]
        row = (public_rows[target] ||= { id: target })
        row[:activity_at] = [row[:activity_at], topic.created_at].compact.max
        terms = topic.custom_fields[MarketTopicsController::TERMS_FIELD] || {}
        amount = terms["amount_cents"].to_i
        next unless amount.positive?

        cents_key = :"#{side}_cents"
        row[cents_key] = (row[cents_key].to_i + amount).to_s
        row[:"#{side}_minimum"] = true if terms["max_amount_cents"].to_i > amount
        excluded_authors[target].add([topic.user_id, side])
      end

      legacy = SecondaryInterest.new(@guardian).groups(company_level: true,
        target_key: (targets.first if targets.one?), excluded_authors: excluded_authors)
      legacy.index_by { |row| row[:id] }.merge(public_rows) do |_target, old, current|
        row = old.merge(current)
        row[:activity_at] = [old[:activity_at], current[:activity_at]].compact.max
        %i[buy_cents sell_cents].each do |key|
          row[key] = (old[key].to_i + current[key].to_i).to_s if old[key] || current[key]
        end
        row
      end
    end

    private

    def summarize(prefix, targets)
      interest = interest_signals(targets.keys.map { |id| "#{prefix}-#{id}" })
      tags = CompanyDirectory.tag_options("Companies", @guardian).index_by { |tag| tag[:id] }
      tag_ids = targets.values.compact.uniq & tags.keys
      offerings = offering_signals(tag_ids, tags)
      updates = update_signals(tag_ids)
      targets.each_with_object({}) do |(id, tag_id), result|
        row = interest["#{prefix}-#{id}"] || {}
        totals = { "buy" => row[:buy_cents], "sell" => row[:sell_cents] }.compact.transform_values do |cents|
          amount = cents.to_i
          amount <= FinancialSubmissions::MAX_AMOUNT_CENTS ? amount : cents
        end
        listing = offerings.fetch(tag_id, {})
        open_count = listing[:count].to_i
        result[id] = { interest_totals: totals,
          interest_minimums: { "buy" => row[:buy_minimum], "sell" => row[:sell_minimum] }.compact,
          market_activity_at: [row[:activity_at], listing[:activity_at], updates[tag_id]].compact.max,
          open_offerings: open_count, open_offering: open_count.positive?, open_offerings_url: listing[:url],
          market_url: ("/securities/interest/#{row[:id]}" if row.present?) }
      end
    end

    def update_signals(tag_ids)
      category = Category.find_by(id: SiteSetting.svdex_introductions_category_id, read_restricted: false)
      return {} unless category && tag_ids.any? && @guardian.can_see?(category)

      CompanyDirectory.updates_scope(category, @guardian).where(tags: { id: tag_ids }).group("tags.id").maximum(:created_at)
    end

    def offering_signals(tag_ids, tags)
      category = SecuritiesDirectory.public_category
      return {} unless category && tag_ids.any? && @guardian.can_see?(category)

      restricted_topics = TopicTag.joins(:tag).where(tags: { name: "506b" }).select(:topic_id)
      secondary_topics = TopicCustomField.where(name: DEAL_TYPE_FIELD, value: "secondary").select(:topic_id)
      CompanyDirectory.offering_scope(Guardian.new).secured(@guardian).where(category_id: category.id)
        .where.not(id: restricted_topics).where.not(id: secondary_topics).joins(:first_post, :topic_tags)
        .where(posts: { hidden: false, deleted_at: nil }, topic_tags: { tag_id: tag_ids })
        .group("topic_tags.tag_id").pluck("topic_tags.tag_id", Arel.sql("MAX(topics.created_at)"),
          Arel.sql("COUNT(DISTINCT topics.id) FILTER (WHERE NOT topics.closed AND NOT topics.archived)"))
        .to_h do |tag_id, activity_at, count|
          tag = tags.fetch(tag_id)
          url = "/tags#{category.url}/#{tag[:slug]}/#{tag_id}?svdex_active=1" if count.positive?
          [tag_id, { activity_at: activity_at, count: count, url: url }]
        end
    end
  end
end
