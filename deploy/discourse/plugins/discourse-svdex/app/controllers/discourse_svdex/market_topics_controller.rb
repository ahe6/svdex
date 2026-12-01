# frozen_string_literal: true

module DiscourseSvdex
  class MarketTopicsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login only: [:create, :destroy]
    before_action { response.headers["Cache-Control"] = "private, no-store" }

    TARGET_FIELD = "svdex_market_topic_company"
    AUDIENCE_FIELD = "svdex_market_topic_category"
    TERMS_FIELD = "svdex_market_topic_terms"
    TAGS = { "buy" => "buy-interest", "sell" => "sell-interest" }.freeze
    VERIFIED_TIERS_USD = [10_000, 50_000, 100_000, 250_000, 500_000, 1_000_000, 5_000_000].freeze

    def self.public_category
      Category.find_by(slug: "interest", parent_category_id: nil, read_restricted: false)
    end

    def self.interest_topic?(topic)
      category_ids = [public_category&.id, DealVisibility.private_asks&.id].compact
      category_ids.include?(topic.category_id) && topic.tags.exists?(name: TAGS.values)
    end

    def self.open_topics(guardian, targets)
      category = public_category
      return Topic.none unless category && guardian.can_see?(category)

      open_scope([category, DealVisibility.private_asks(category)].compact, targets).secured(guardian)
    end

    def self.open_scope(categories, targets)
      Topic.visible.listable_topics
        .where(category_id: categories.map(&:id), archetype: Archetype.default, closed: false, archived: false)
        .where.not(id: categories.filter_map(&:topic_id))
        .where(id: TopicCustomField.where(name: TARGET_FIELD, value: targets).select(:topic_id))
        .joins(:first_post).where(posts: { hidden: false, deleted_at: nil })
    end

    def self.side(topic)
      sides = topic.tags.map(&:name) & TAGS.values
      TAGS.key(sides.first) if sides.one?
    end

    def index
      target, company = organization!
      topics = self.class.open_topics(guardian, [target]).includes(:tags, :user).order(created_at: :desc, id: :desc).to_a
      Topic.preload_custom_fields(topics, [TERMS_FIELD, TARGET_FIELD])
      sides = company[:fund] ? ["buy"] : TAGS.keys
      topics.select! { |topic| self.class.side(topic) == "buy" } if company[:fund]
      by_side = topics.group_by { |topic| self.class.side(topic) }
      public_category = self.class.public_category
      can_post = can_publish?(public_category)
      shareable_tiers = {}
      boards = sides.index_with do |side|
        entries = by_side.fetch(side, [])
        if can_post && (review = verification_scope(side, target).find_by(user_id: current_user.id))
          shareable_tiers[side] = verification_tier(review)
        end
        review_ids = entries.filter_map { |topic| topic.custom_fields[TERMS_FIELD]&.dig("shared_verification", "id") }
        shared_reviews = review_ids.empty? ? {} : verification_scope(side, target).where(id: review_ids).index_by(&:id)
        entries.map do |topic|
          exemption = side == "sell" ? OfferingStructure.resale_exemption(topic) : nil

          terms = topic.custom_fields[TERMS_FIELD] || {}
          poster_name = if topic.user_id == company[:issuer_id]
            company[:name]
          elsif SiteSetting.enable_names
            topic.user&.name.presence
          end
          row = { id: topic.id, title: topic.title, url: topic.relative_url,
            username: topic.user&.username, created_at: topic.created_at,
            poster_name: poster_name || topic.user&.username,
            exemption: exemption,
            security: terms["security"], amount_cents: terms["amount_cents"], max_amount_cents: terms["max_amount_cents"],
            owned: topic.user_id == current_user&.id }
          share = terms["shared_verification"]
          review = shared_reviews[share&.dig("id")]
          if topic.category_id == public_category.id && review && review.user_id == topic.user_id &&
              VERIFIED_TIERS_USD.include?(share["tier_usd"]) && review.amount_cents >= share["tier_usd"] * 100
            row[:verified_tier_usd] = share["tier_usd"]
          end
          row
        end
      end
      private_asks = DealVisibility.private_asks
      can_see_private_asks = private_asks && guardian.can_see?(private_asks)
      if !company[:fund] && private_asks && !can_see_private_asks
        # The company page can show an anonymous row, without amounts, authors,
        # timestamps, native topic IDs or links from the protected category.
        locked = self.class.open_scope([private_asks], [target])
          .joins(:tags).where(tags: { name: "4a7" }).limit(50).count
        locked.times do |index|
          boards["sell"] << { id: "restricted-ask-#{index}", restricted: true }
        end
      end

      published = CompanyMarket.new(guardian).interest_signals([target], topics: topics)[target]
      fields = company[:fund] ? %i[buy_cents buy_minimum] : %i[buy_cents sell_cents buy_minimum sell_minimum details]
      exemptions = []
      unless company[:fund]
        exemptions = OfferingStructure::RESALE_EXEMPTIONS.map do |id, label|
          restricted = id == "4a7"
          { id: id, label: label, restricted: restricted, available: restricted ? can_publish?(private_asks) : can_post }
        end
      end
      render_json_dump(boards: boards, can_post_public: can_post, shareable_verification_tiers: shareable_tiers.compact,
        ask_exemptions: exemptions, asks_public_only: !company[:fund] && !can_see_private_asks,
        published: published&.slice(*fields))
    end

    def create
      raise Discourse::InvalidParameters.new(:audience) if params[:audience].present? && params[:audience] != "public"

      RateLimiter.new(current_user, "svdex-market-topic", 8, 1.minute).performed!
      target, company = organization!
      side = params[:side].to_s
      tag = TAGS[side]
      raise Discourse::InvalidParameters.new(:side) unless tag && (!company[:fund] || side == "buy")

      exemption = params[:exemption].presence
      if side == "sell"
        raise Discourse::InvalidParameters.new(:exemption) unless OfferingStructure::RESALE_EXEMPTIONS.key?(exemption)
      elsif exemption
        raise Discourse::InvalidParameters.new(:exemption)
      end
      public_category = self.class.public_category
      category = exemption == "4a7" ? DealVisibility.private_asks(public_category) : public_category
      raise Discourse::InvalidAccess unless can_publish?(category)
      if category.read_restricted?
        raise Discourse::InvalidParameters.new(:audience) if params[:audience].present?
        raise Discourse::InvalidParameters.new(:share_verified_tier) if params[:share_verified_tier].present?
      end

      title = params[:title].to_s.strip
      description = params[:description].to_s.strip
      raise Discourse::InvalidParameters.new(:title) unless title.length.between?(SiteSetting.min_topic_title_length, SiteSetting.max_topic_title_length)
      raise Discourse::InvalidParameters.new(:description) unless description.length.between?(SiteSetting.min_first_post_length, 4000)

      security = SecondaryInterest.clean_text!(params[:security], :security)
      amounts = market_amounts!
      terms = { "security" => security, "amount_cents" => amounts.first, "max_amount_cents" => amounts[1] }.compact
      if params[:share_verified_tier].present?
        review = verification_scope(side, target).find_by(user_id: current_user.id)
        tier = verification_tier(review) if review
        unless tier && params[:share_verified_tier].to_s == tier.to_s
          return render_json_error("Your verified tier changed. Reopen this form before sharing it.", status: :unprocessable_entity)
        end
        terms["shared_verification"] = { "id" => review.id, "tier_usd" => tier }
      end
      raw = [
        "Nonbinding #{side == 'buy' ? 'bid' : 'ask'} for [#{company[:name].gsub(/[\[\]\\]/) { |char| "\\#{char}" }}](#{company[:url]}).",
        ("**Security:** #{security}" if security),
        "**Amount:** #{params[:amount].strip} USD",
        ("**Exemption:** #{OfferingStructure::RESALE_EXEMPTIONS.fetch(exemption)}" if exemption),
        description,
      ].compact.join("\n\n")
      result = NewPostManager.new(current_user, title: title, raw: raw, category: category.id, tags: [tag],
        svdex_market_topic: { "target" => target, "category_id" => category.id, "restricted" => category.read_restricted?,
          "exemption" => exemption, "terms" => terms }).perform
      return render_json_error(result.errors.full_messages, status: :unprocessable_entity) unless result.success?

      if result.post
        render_json_dump(id: result.post.topic_id, url: result.post.topic.relative_url)
      else
        render_json_dump(pending: true)
      end
    end

    def destroy
      target, = organization!
      topic = Topic.find_by(id: params[:id], user_id: current_user.id, archetype: Archetype.default)
      raise Discourse::NotFound unless topic && guardian.can_see_topic?(topic) &&
        self.class.interest_topic?(topic) &&
        TopicCustomField.exists?(topic_id: topic.id, name: TARGET_FIELD, value: target)

      topic.with_lock { topic.update_status("closed", true, current_user) unless topic.closed? }
      render_json_dump(success: true)
    end

    private

    def verification_scope(side, target)
      type, id = target.split("-", 2)
      target_type = type == "profile" ? "company" : "account"
      today = Date.current
      InterestVerification.where(side: side, target_type: (target_type if side == "sell"),
        target_id: (id.to_i if side == "sell"), superseded_at: nil, revoked_at: nil)
        .where("checked_on <= ? AND expires_on >= ?", today, today)
    end

    def verification_tier(review)
      VERIFIED_TIERS_USD.reverse_each.find { |usd| usd * 100 <= review.amount_cents }
    end

    def market_amounts!
      value = params[:amount]
      raise Discourse::InvalidParameters.new(:amount) unless value.is_a?(String) && value.present? && value.length <= 50

      parts = value.strip.split(/\s*[-–]\s*/, -1)
      raise Discourse::InvalidParameters.new(:amount) unless parts.length.between?(1, 2)

      amounts = parts.map { |part| FinancialSubmissions.amount_cents!(part, currency: "USD") }
      raise Discourse::InvalidParameters.new(:amount) if amounts.length == 2 && amounts.last <= amounts.first

      amounts
    end

    def can_publish?(category)
      !!(SiteSetting.svdex_interest_enabled && current_user && category && guardian.can_see?(category) &&
        guardian.can_create_topic_on_category?(category))
    end

    def organization!
      match = params[:target].to_s.match(/\A(profile|account)-([1-9]\d{0,14})\z/)
      raise Discourse::NotFound unless match

      if match[1] == "profile"
        raise Discourse::NotFound unless defined?(Prototypes::CompanyProfiles) && Prototypes::CompanyRelationships.ready?
        record = Prototypes::CompanyProfileRecord.find_by(id: match[2], kind: %w[companies funds], listed: true)
        raise Discourse::NotFound unless Prototypes::CompanyRelationships.visible?(record, guardian) &&
          Prototypes::CompanyRelationships.visible?(record, Guardian.new)
        return [match[0], { name: record.name, url: record.profile_url, issuer_id: record.official_account_id, fund: record.kind == "funds" }]
      end

      user = User.find_by(id: match[2])
      raise Discourse::NotFound unless FinancialSubmissions.visible_organization?(user, guardian) &&
        FinancialSubmissions.visible_organization?(user, Guardian.new)

      fund = user.groups.exists?(name: SiteSetting.svdex_funds_group_name)
      if defined?(Prototypes::CompanyProfiles) && Prototypes::CompanyRelationships.ready?
        record = Prototypes::CompanyProfiles.canonical_for_account(user, fund ? "funds" : "companies")
        return ["profile-#{record.id}", { name: record.name, url: record.profile_url, issuer_id: record.official_account_id || user.id, fund: fund }] if record
      end
      [match[0], { name: user.name.presence || user.username, url: "#{user.relative_url}/summary", issuer_id: user.id, fund: fund }]
    end
  end
end
