# frozen_string_literal: true

module DiscourseSvdex
  module DealVisibility
    PREVIEW_FIELD = "svdex_anonymous_offering_preview"
    PRIVATE_ASKS_SLUG = "private-asks"
    AMOUNT = /\A(?:(?:USD|CAD|EUR|GBP|[$€£])\s*)?\d+(?:,\d{3})*(?:\.\d+)?(?:\s*[KMB])?\z/i
    RATE = /\A\d+(?:\.\d+)?\s*%(?:\s*(?:\/\s*(?:yr|year)|annually|per year))?\z/i
    FIGURES = %w[offering_size minimum funds_raised valuation_cap strike_price].index_with { AMOUNT }
      .merge(%w[interest_rate conversion_discount].index_with { RATE })
      .merge("expiration" => /\A\d{4}-\d{2}-\d{2}\z/, "post_money_valuation_usd" => /\A\d{1,16}\z/)
      .freeze

    def self.public_offering?(topic)
      (topic.tags.map(&:name) & OfferingStructure::EXEMPTION_TAGS) == ["506c"]
    end

    def self.private_offering_category?(category_id)
      id = SiteSetting.svdex_private_offerings_category_id.to_i
      id.positive? && category_id == id
    end

    def self.private_offering_classified?(topic)
      topic.custom_fields[DiscourseSvdex::DEAL_TYPE_FIELD] == "secondary" ||
        (topic.tags.map(&:name) & OfferingStructure::EXEMPTION_TAGS) == ["506b"]
    end

    def self.classified_offerings(scope)
      private_id = SiteSetting.svdex_private_offerings_category_id.to_i
      return scope unless private_id.positive?

      tags = TopicTag.joins(:tag)
      section_506b = tags.where(tags: { name: "506b" })
        .where.not(topic_id: tags.where(tags: { name: OfferingStructure::EXEMPTION_TAGS - ["506b"] }).select(:topic_id))
        .select(:topic_id)
      resales = TopicCustomField.where(name: DiscourseSvdex::DEAL_TYPE_FIELD, value: "secondary").select(:topic_id)
      scope.where("topics.category_id != ? OR topics.id IN (?) OR topics.id IN (?)", private_id, section_506b, resales)
    end

    def self.restricted_ask?(topic)
      tags = topic.tags.map(&:name)
      tags.include?("sell-interest") && tags.include?("4a7")
    end

    def self.private_offerings
      Category.find_by(id: SiteSetting.svdex_private_offerings_category_id, read_restricted: true)
    end

    def self.private_asks(public_category = MarketTopicsController.public_category)
      return unless public_category
      Category.find_by(parent_category_id: public_category.id, slug: PRIVATE_ASKS_SLUG, read_restricted: true)
    end

    def self.configure_asks!(actor)
      parent = MarketTopicsController.public_category
      offerings = private_offerings
      return unless parent && offerings

      category = Category.find_or_initialize_by(parent_category_id: parent.id, slug: PRIVATE_ASKS_SLUG)
      category.assign_attributes(name: "Private asks", color: parent.color, text_color: parent.text_color,
        user: actor, allow_global_tags: false, allowed_tag_groups: parent.tag_groups.pluck(:name),
        required_tag_groups: parent.category_required_tag_groups.includes(:tag_group).map { |entry|
          { "name" => entry.tag_group.name, "min_count" => entry.min_count }
        })
      category.set_permissions(offerings.permissions_params)
      category.save!
      raise "Private asks must remain restricted" unless category.read_restricted?
      category
    end

    def self.listing_category?(category_id)
      [SiteSetting.svdex_listings_category_id, SiteSetting.svdex_public_offerings_category_id]
        .any? { |id| id.to_i.positive? && id.to_i == category_id }
    end

    def self.validate_offering_exemption!(topic)
      return unless topic.archetype == Archetype.default
      if listing_category?(topic.category_id) && !public_offering?(topic)
        raise Discourse::InvalidParameters, I18n.t("svdex.public_offering_exemption")
      end
      if private_offering_category?(topic.category_id) && topic.visible? && !private_offering_classified?(topic)
        raise Discourse::InvalidParameters, I18n.t("svdex.private_offering_exemption")
      end
    end

    # Native topic editing and its tag assignment run in the same transaction.
    def self.restrict_ask!(topic)
      return unless topic.archetype == Archetype.default && restricted_ask?(topic)
      parent = MarketTopicsController.public_category
      category = private_asks(parent)
      return unless [parent&.id, category&.id].compact.include?(topic.category_id)
      raise Discourse::InvalidAccess unless category

      topic.custom_fields[MarketTopicsController::AUDIENCE_FIELD] = category.id.to_s
      if topic.category_id == category.id
        topic.save_custom_fields if topic.persisted?
      elsif topic.persisted?
        move!(topic, category)
      else
        topic.category = category
      end
    end

    def self.move!(topic, category)
      unless topic.change_category_to_id(category.id, silent: true) && topic.reload.category_id == category.id
        raise "Could not restrict topic #{topic.id}"
      end
    end

    def self.restrict_existing!(parent, public_category, private_category, private_asks)
      Topic.where(category_id: [parent.id, public_category.id]).where(archetype: Archetype.default)
        .where.not(id: [parent.topic_id, public_category.topic_id].compact).find_each do |topic|
        topic.with_lock do
          if public_offering?(topic)
            move!(topic, public_category) if topic.category_id == parent.id
          else
            # Only existing publicly visible rows get a public preview.
            if topic.visible? && !topic.closed? && !topic.archived? && topic.first_post && !topic.first_post.hidden?
              topic.custom_fields[PREVIEW_FIELD] = { "terms" => preview_terms(topic) }
              topic.save_custom_fields
            end
            topic.update!(visible: false) unless private_offering_classified?(topic)
            move!(topic, private_category)
          end
        end
      end
      Topic.visible.where(category_id: private_category.id, archetype: Archetype.default)
        .where.not(id: private_category.topic_id).find_each do |topic|
          topic.with_lock { topic.update!(visible: false) unless private_offering_classified?(topic) }
        end
      if private_asks
        Topic.where(category_id: private_asks.parent_category_id, archetype: Archetype.default)
          .joins(:tags).where(tags: { name: "4a7" }).find_each do |topic|
            topic.with_lock { restrict_ask!(topic) }
          end
      end
    end

    def self.listing_previews(guardian)
      topics = listing_preview_scope(guardian).limit(50).to_a
      Topic.preload_custom_fields(topics, [PREVIEW_FIELD])
      topics.filter_map do |topic|
        terms = topic.custom_fields[PREVIEW_FIELD]&.fetch("terms")
        next unless terms
        # Legacy snapshots can predate classification. Only add the reviewed
        # exemption to the existing anonymous snapshot.
        terms.merge("exemption" => "506(b)")
      end
    end

    def self.has_listing_preview?(guardian)
      listing_preview_scope(guardian).exists?
    end

    def self.listing_preview_scope(guardian)
      category = private_offerings
      return Topic.none if !category || guardian.can_see?(category)

      classified_offerings(Topic.visible.listable_topics)
        .where(category_id: category.id, archetype: Archetype.default, closed: false, archived: false)
        .where(id: TopicCustomField.where(name: PREVIEW_FIELD).select(:topic_id))
        .where.not(id: TopicCustomField.where(name: DiscourseSvdex::DEAL_TYPE_FIELD, value: "secondary").select(:topic_id))
        .joins(:first_post).where(posts: { hidden: false, deleted_at: nil }).order(:id)
    end
    private_class_method :listing_preview_scope

    def self.preview_terms(topic)
      values = topic.custom_fields
      preview = FIGURES.filter_map do |name, pattern|
        value = values["svdex_#{name}"].to_s.strip
        [name, value] if pattern.match?(value)
      end.to_h
      instrument = values["svdex_instrument_type"]
      preview["instrument_type"] = instrument if DiscourseSvdex::INSTRUMENT_TYPES.include?(instrument)
      exemptions = topic.tags.map(&:name) & OfferingStructure::EXEMPTION_TAGS
      if exemptions.one?
        label = { "506b" => "506(b)" }.merge(OfferingStructure::RESALE_EXEMPTIONS)[exemptions.first]
        preview["exemption"] = label if label
      end
      preview
    end
  end
end
