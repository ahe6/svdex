# frozen_string_literal: true

module DiscourseSvdex
  class OfferingInterestBoard
    SIDES = %w[buy sell].freeze
    INFORMATION_HTML = {
      elements: %w[p br a strong b em i ul ol li blockquote],
      attributes: { "a" => %w[href rel] },
      protocols: { "a" => { "href" => ["http", "https", :relative] } },
      remove_contents: %w[script style iframe audio video object svg],
    }.freeze

    attr_reader :topic

    def initialize(topic_id, guardian)
      @guardian = guardian
      @topic = CompanyDirectory.offering_scope(guardian).find_by(id: topic_id)
      raise Discourse::NotFound unless FinancialSubmissions.visible_offering?(topic, guardian)
    end

    def endpoint
      "/securities-offerings/#{topic.id}/interest"
    end

    def url
      "/securities/interest/offering-#{topic.id}"
    end

    def editable?
      SiteSetting.svdex_interest_enabled && open? && target.present?
    end

    def public_sharing?
      InterestIndication.public_totals? && open? && public_source? &&
        target.present? && target == resolve_target(Guardian.new)
    end

    def matches?(row)
      target.present? && target.all? { |key, value| row[key] == value }
    end

    def market_for(side)
      side == "sell" || listing["deal_type"] == "secondary" ? "secondary" : "primary"
    end

    def payload
      public_sharing = public_sharing?
      published = public_sharing ? InterestIndication.aggregate_scope(@guardian).current.merge(listing_scope) : InterestIndication.none
      totals = published.group(:side).sum(:amount_cents)
      approved = published.where.not(detail_consent_at: nil).where.not(detail_reviewed_at: nil)
      rows = SIDES.flat_map { |side| approved.where(side: side).order(updated_at: :desc, id: :desc).limit(100).to_a }
        .sort_by { |row| [row.updated_at, row.id] }.reverse
      own = own_scope.current.to_a
      owner_rows = own.reject { |row| rows.any? { |entry| entry.id == row.id } }
      profile = issuer_profile
      documents = topic.first_post&.cooked
      {
        id: "offering-#{topic.id}", name: topic.title, offering: true, listing: listing,
        contact_chat_username: ListingConversations.chat_recipient(topic, @guardian)&.username,
        private_offering: topic.category.read_restricted? || topic.category_id == SiteSetting.svdex_private_offerings_category_id.to_i,
        exemption_tags: topic.tags.where(name: %w[506b 506c 4a7]).pluck(:name),
        issuer_name: profile&.fetch(:name), profile_url: profile&.fetch(:url),
        issuer_profile: profile&.except(:tag),
        **CompanyDirectory.recent_updates(profile&.fetch(:tag), @guardian, limit: 2),
        documents: documents,
        additional_information: additional_information(documents, profile),
        closed: !open?, allow_public_interest: SiteSetting.svdex_interest_enabled && open? && public_source?,
        interest_endpoint: editable? && own.any? ? endpoint : nil,
        public_sharing: public_sharing, buy_market: market_for("buy"),
        buy_cents: totals["buy"]&.to_s, sell_cents: totals["sell"]&.to_s,
        details: rows.map { |row| display_row(row, mine: row.user_id == @guardian.user&.id) } +
          owner_rows.map { |row| display_row(row, mine: true, private_entry: true) },
        aggregate_only: published.where(detail_reviewed_at: nil).exists?,
        buy_aggregate_only: published.where(side: "buy").where("detail_consent_at IS NULL OR detail_reviewed_at IS NULL").exists?,
      }
    end

    def own_entries
      own_scope.order(:side).map { |row| owner_entry(row) }
    end

    def save!(side, data)
      raise Discourse::InvalidAccess unless editable? && @guardian.user
      raise Discourse::InvalidParameters.new(:side) unless SIDES.include?(side)
      raise Discourse::InvalidParameters.new(:confirmation) unless %w[nonbinding nonbinding-public-v1].include?(data["confirmation"])
      cents = FinancialSubmissions.amount_cents!(data["amount"], currency: data["currency"])
      details = SecondaryInterest.fields!(data.merge("secondary_board" => "1"), side)
      consent = public_sharing? && data["confirmation"] == "nonbinding-public-v1"
      @guardian.user.with_lock do
        row = InterestIndication.where(topic_id: topic.id, listing_scoped: true)
          .find_by(user: @guardian.user, side: side)
        raise Discourse::InvalidAccess unless row
        raise Discourse::InvalidAccess if row.persisted? && !matches?(row)
        row.assign_attributes(
          **target, **details, amount_cents: cents, currency: "USD", market: market_for(side),
          source_was_restricted: row.source_was_restricted || !public_source?,
          aggregate_consent_at: consent ? Time.current : nil,
          detail_consent_at: consent && data["public_detail"] == "1" ? Time.current : nil,
          detail_reviewed_at: nil, detail_reviewer_id: nil, withdrawn_at: nil, expires_at: 30.days.from_now,
        )
        raise Discourse::InvalidParameters.new(:interest) unless row.save
        owner_entry(row)
      end
    end

    private

    def additional_information(documents, profile)
      return if documents.blank?

      html = Sanitize.fragment(documents, INFORMATION_HTML)
      fragment = Nokogiri::HTML5.fragment(html)
      text = fragment.text.squish
      return if text.blank?

      introduction = listing["summary"].presence || profile&.[](:description).presence || profile&.[](:summary)
      return if text == introduction.to_s.squish && !fragment.at_css("a[href]")

      html
    end

    def open?
      !topic.closed? && !topic.archived?
    end

    def public_source?
      !topic.category.read_restricted? && !topic.tags.exists?(name: "506b") &&
        FinancialSubmissions.visible_offering?(topic, Guardian.new)
    end

    def listing
      @listing ||= DiscourseSvdex::FIELDS.keys.to_h { |key| [key.delete_prefix("svdex_"), topic.custom_fields[key].to_s] }
    end

    def issuer
      return @issuer if defined?(@issuer)
      @issuer = CompanyDirectory.interest_organization(topic, @guardian)
    end

    def target
      return @target if defined?(@target)
      @target = resolve_target(@guardian, issuer)
    end

    def resolve_target(guardian, account = CompanyDirectory.interest_organization(topic, guardian))
      if defined?(Prototypes::CompanyProfileRecord) && Prototypes::CompanyProfileRecord.table_exists? &&
          Prototypes::CompanyRelationships.ready?
        if account
          profile = Prototypes::CompanyProfiles.canonical_for_account(User.find(account[:id]), account[:kind])
        else
          visible_tags = CompanyDirectory.tag_options("Companies", guardian).map { |tag| tag[:id] } & topic.tags.pluck(:id)
          profiles = Prototypes::CompanyProfileRecord.where(kind: %w[companies funds], listed: true, official_account_id: nil)
            .where("facts ->> 'company_tag_id' IN (?)", visible_tags.map(&:to_s)).limit(2).to_a
          profile = profiles.first if profiles.one?
        end
        return { company_profile_id: profile.id } if profile
      end
      { organization_id: account[:id] } if account
    end

    def listing_scope
      return InterestIndication.none unless target
      InterestIndication.where(topic_id: topic.id, listing_scoped: true, **target)
    end

    def issuer_profile
      if target&.key?(:company_profile_id)
        profile = Prototypes::CompanyProfileRecord.find_by(id: target[:company_profile_id])
        return unless Prototypes::CompanyRelationships.visible?(profile, @guardian)

        return issuer_details(profile.name, profile.profile_url, profile.summary, profile.facts).merge(
          id: profile.id,
          logo_template: Prototypes::CompanyProfiles.identity(profile)[:logo_template],
          key_people: Prototypes::CompanyProfiles.references(profile, "profile_key_people", @guardian),
          description: profile.facts["description"],
        )
      end
      return unless target && issuer

      account = User.find_by(id: issuer[:id])
      return unless account && @guardian.public_can_see_profiles? && @guardian.can_see_profile?(account)

      facts = CompanyDirectory::FIELDS.transform_values { |field| account.custom_fields[field] }
      issuer_details(issuer[:name], "#{account.relative_url}/summary", CompanyDirectory.summary(account), facts).merge(
        logo_template: account.avatar_template,
        key_people: CompanyDirectory.metadata(account, @guardian).fetch(:key_people, []),
      )
    end

    def issuer_details(name, url, summary, facts)
      tag = CompanyDirectory.tag_options("Companies", @guardian).find { |item| item[:id] == facts["company_tag_id"].to_i }
      sector = CompanyDirectory.tag_options("Sectors", @guardian).find { |item| item[:id] == facts["sector_tag_id"].to_i }
      { name: name, url: url, summary: summary, tag: tag, sector: sector&.fetch(:name),
        stage: facts["stage"], location: facts["headquarters_country"],
        last_valuation_usd: facts["last_valuation_usd"], total_funding_usd: facts["total_funding_usd"] }
    end

    def own_scope
      return InterestIndication.none unless @guardian.user
      listing_scope.where(user: @guardian.user)
    end

    def display_row(row, mine:, private_entry: false)
      { side: row.side, amount_cents: row.amount_cents.to_s, security_class: row.security_class,
        instrument_type: row.instrument_type, mine: mine, private_entry: private_entry }
    end

    def owner_entry(row)
      display_row(row, mine: true, private_entry: true).merge(
        amount_cents: row.amount_cents, market: row.market,
        withdrawn_at: row.withdrawn_at, active: FinancialSubmissions.state(row) == "current",
        public_detail_consent: row.detail_consent_at.present?, round_reference: row.round_reference,
      )
    end
  end

  class OfferingInterestController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login
    before_action { response.headers["Cache-Control"] = "private, no-store" }
    before_action { raise Discourse::NotFound unless SiteSetting.svdex_interest_enabled }

    def index
      render_json_dump(interest: board.own_entries)
    end

    def update
      RateLimiter.new(current_user, "svdex-interest-write", 30, 1.minute).performed!
      data = params.require(:interest).permit(
        :amount, :currency, :confirmation, :instrument_type, :security_class, :round_reference, :public_detail,
      ).to_h
      render_json_dump(interest: board.save!(params[:side].to_s, data))
    end

    private

    def board
      OfferingInterestBoard.new(params[:topic_id], guardian)
    end
  end
end
