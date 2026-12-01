# frozen_string_literal: true

require "digest"

module DiscourseSvdex
  class SecondaryInterest
    INSTRUMENT_TYPES = %w[equity safe convertible_note debt warrant fund_interest asset other].freeze

    # Names and round references never stand in for a share class. An explicitly
    # identified class can receive interest across multiple financing rounds.
    def self.fields!(data, side)
      type = data["instrument_type"].presence
      security_class = clean_text!(data["security_class"], :security_class)
      round = clean_text!(data["round_reference"], :round_reference)
      if type && !INSTRUMENT_TYPES.include?(type)
        raise Discourse::InvalidParameters.new(:instrument_type)
      end
      if data["secondary_board"] == "1" && side == "sell" && (!type || !security_class)
        raise Discourse::InvalidParameters.new(:security_class)
      end
      if type.present? != security_class.present? || (round && !security_class)
        raise Discourse::InvalidParameters.new(:security_class)
      end
      { instrument_type: type, security_class: security_class, round_reference: round }
    end

    def self.clean_text!(value, key)
      return if value.blank?
      unless value.is_a?(String) && value.length <= 120 && !value.match?(/[[:cntrl:]<>]/)
        raise Discourse::InvalidParameters.new(key)
      end
      value.squish.presence
    end

    def initialize(guardian)
      @guardian = guardian
      @public = Guardian.new
    end

    def groups(company_level: false, target_key: nil, excluded_authors: {})
      return [] unless InterestIndication.public_totals?

      # A row in this board must pass the same verified capacity and consent
      # gate as published totals, plus this board's instrument/source rules.
      scope =
        InterestIndication.aggregate_scope(@guardian).issuer_level.current
          .where("side = 'buy' OR (instrument_type IS NOT NULL AND security_class IS NOT NULL)")
          .includes(organization: :user_profile, topic: [:category, :first_post])
      if InterestIndication.reflect_on_association(:company_profile)
        scope = scope.includes(:company_profile)
      end
      scope = company_scope(scope, target_key) if target_key
      rows = scope.filter_map do |row|
        next unless source_visible?(row)
        target = visible_target(row)
        next unless target
        next if target_key && target[:key] != target_key
        next if excluded_authors[target[:key]]&.include?([row.user_id, row.side])
        next if company_level && target[:fund]
        needs_instrument = target[:fund] || row.instrument_type.present? && row.instrument_type != "equity"
        next if needs_instrument && !row.security_class.present?
        # Instrument labels are public only where the contributor agreed to
        # publish the label and the amount together.
        next if needs_instrument && !detail_visible?(row)
        key = [target[:key]]
        instrument_level = needs_instrument && !company_level
        if instrument_level
          key << Digest::SHA256.hexdigest([row.instrument_type, row.security_class.downcase].join(":"))[0, 20]
        end
        [key.join("-"), target, row, instrument_level]
      end

      # A linked legacy account and independent profile may hold copies of the
      # same indication. Keep the newest per canonical issuer and side.
      rows.sort_by { |_, _, row, _| [row.updated_at, row.id] }.reverse
        .uniq { |_, target, row, _| [target[:key], row.user_id, row.side] }
        .group_by(&:first).map { |key, entries| summarize(key, entries) }
        .sort_by { |group| [group[:name].downcase, group[:id]] }
    end

    def company_detail(id)
      groups(company_level: true, target_key: id).first
    end

    def detail(id)
      if id.match?(/\A(?:account|profile)-\d+\z/)
        company = company_detail(id)
        return company if company
      end
      groups.find { |row| row[:id] == id }
    end

    def eligible_details?(row)
      row.detail_consent_at && row.aggregate_consent_at && !row.source_was_restricted &&
        FinancialSubmissions.state(row) == "current" &&
        (row.side == "buy" || row.security_class.present?) && source_visible?(row) &&
        visible_target(row) && InterestVerification.covered(InterestIndication.where(id: row.id)).exists? &&
        (!row.listing_scoped? || current_listing?(row))
    end

    private

    def company_scope(scope, key)
      type, id = key.split("-", 2)
      return scope.where(organization_id: id) if type == "account"
      return scope.none unless defined?(Prototypes::CompanyProfileRecord) &&
        InterestIndication.column_names.include?("company_profile_id")

      profile = Prototypes::CompanyProfileRecord.find_by(id: id)
      return scope.none unless profile

      own = scope.where(company_profile_id: id)
      if profile.official_account_id
        own.or(scope.where(organization_id: profile.official_account_id))
      elsif (tag_id = profile.facts["company_tag_id"]).present?
        accounts = UserCustomField.where(name: CompanyDirectory::FIELDS.fetch("company_tag_id"),
          value: tag_id.to_s).select(:user_id)
        own.or(scope.where(organization_id: accounts))
      else
        own
      end
    end

    def current_listing?(row)
      return false unless row.topic_id
      OfferingInterestBoard.new(row.topic_id, @public).matches?(row)
    rescue Discourse::NotFound
      false
    end

    def detail_visible?(row)
      row.detail_consent_at && row.detail_reviewed_at
    end

    def source_visible?(row)
      return true unless row.topic_id
      topic = row.topic
      topic && topic.visible? && !topic.closed? && !topic.archived? &&
        !topic.category&.read_restricted? && FinancialSubmissions.visible_offering?(topic, @public) &&
        @guardian.can_see?(topic) && !topic.tags.exists?(name: "506b")
    end

    def visible_target(row)
      if row.respond_to?(:company_profile) && row.company_profile
        return profile_target(row.company_profile)
      end

      account = row.organization
      return unless FinancialSubmissions.visible_organization?(account, @public) &&
        FinancialSubmissions.visible_organization?(account, @guardian)

      fund = account.groups.exists?(name: SiteSetting.svdex_funds_group_name)
      if defined?(Prototypes::CompanyProfileRecord) && Prototypes::CompanyProfileRecord.table_exists?
        linked = Prototypes::CompanyProfiles.canonical_for_account(account, fund ? "funds" : "companies")
        return profile_target(linked) if linked
      end
      { key: "account-#{account.id}", name: account.name.presence || account.username,
        url: "#{account.relative_url}/summary", fund: fund,
        summary: CompanyDirectory.summary(account),
        valuation: account.custom_fields[CompanyDirectory::FIELDS.fetch("last_valuation_usd")] }
    end

    def profile_target(profile)
      return unless profile.listed && %w[companies funds].include?(profile.kind)
      { key: "profile-#{profile.id}", name: profile.name, url: profile.profile_url,
        fund: profile.kind == "funds" || profile.facts["entity_type"] == "spv",
        summary: profile.summary.presence,
        valuation: profile.facts["last_valuation_usd"] }
    end

    def summarize(key, entries)
      _, target, first, instrument_level = entries.first
      records = entries.map { |entry| entry[2] }
      cents = records.group_by(&:side).transform_values { |side| side.sum(&:amount_cents).to_s }
      details = records.select { |row| detail_visible?(row) }.map do |row|
        { side: row.side, amount_cents: row.amount_cents.to_s,
          security_class: row.security_class, instrument_type: row.instrument_type }
      end
      { id: key, name: target[:name], profile_url: target[:url],
        summary: target[:summary],
        security_class: instrument_level ? first.security_class : nil,
        instrument_type: instrument_level ? first.instrument_type : nil,
        instrument_types: details.pluck(:instrument_type).compact.uniq.sort,
        last_valuation_usd: target[:valuation],
        activity_at: records.map { |row| row.market_activity_at || row.created_at }.max,
        buy_cents: cents["buy"], sell_cents: cents["sell"], details: details,
        aggregate_only: records.any? { |row| !detail_visible?(row) } }
    end
  end

  class SecondaryInterestController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: :page

    def page
      render "default/empty"
    end

    def index
      response.headers["Cache-Control"] = "private, no-store"
      board = SecondaryInterest.new(guardian)
      query = params[:q].to_s.strip.downcase.first(120)
      sort = params[:sort].presence || "name"
      raise Discourse::InvalidParameters.new(:sort) unless %w[name buying selling].include?(sort)
      page = params[:page].presence || "1"
      raise Discourse::InvalidParameters.new(:page) unless page.to_s.match?(/\A[1-9]\d{0,4}\z/)
      rows = board.groups(company_level: true)
      if query.present?
        rows.select! do |row|
          [row[:name], *row[:details].pluck(:security_class)].compact.any? { |text| text.downcase.include?(query) }
        end
      end
      unless sort == "name"
        key = sort == "buying" ? :buy_cents : :sell_cents
        rows.sort_by! { |row| [-row[key].to_i, row[:name].downcase, row[:id]] }
      end
      offset = (page.to_i - 1) * 30
      render_json_dump(rows: rows.slice(offset, 30).to_a.map { |row| row.except(:details, :aggregate_only) },
        page: page.to_i, more: rows.length > offset + 30)
    end

    def reviews
      ensure_staff
      response.headers["Cache-Control"] = "private, no-store"
      rows = InterestIndication.where(user_id: params[:user_id], withdrawn_at: nil)
        .where.not(detail_consent_at: nil).where("expires_at > ?", Time.current)
        .order(updated_at: :desc).limit(100)
      board = SecondaryInterest.new(Guardian.new)
      render_json_dump(items: rows.filter_map do |row|
        next unless board.eligible_details?(row)
        target = if row.listing_scoped?
          row.topic.title
        elsif row.respond_to?(:company_profile) && row.company_profile
          row.company_profile.name
        else
          row.organization.name.presence || row.organization.username
        end
        { id: row.id, name: target, side: row.side, instrument_type: row.instrument_type,
          security_class: row.security_class, amount_cents: row.amount_cents, approved: row.detail_reviewed_at.present? }
      end)
    end

    def review
      ensure_staff
      response.headers["Cache-Control"] = "private, no-store"
      row = InterestIndication.find(params[:id])
      approved = params[:approved]
      raise Discourse::InvalidParameters.new(:approved) unless %w[0 1].include?(approved)
      row.with_lock do
        if approved == "1"
          raise Discourse::InvalidAccess unless SecondaryInterest.new(Guardian.new).eligible_details?(row)
          row.update!(detail_reviewed_at: Time.current, detail_reviewer_id: current_user.id)
        else
          row.update!(detail_reviewed_at: nil, detail_reviewer_id: nil)
        end
        StaffActionLogger.new(current_user).log_custom("svdex_secondary_detail_review", indication_id: row.id, approved: approved)
      end
      render_json_dump(success: true)
    end

    def show
      response.headers["Cache-Control"] = "private, no-store"
      if (match = params[:id].to_s.match(/\Aoffering-([1-9]\d{0,14})\z/))
        return render_json_dump(OfferingInterestBoard.new(match[1], guardian).payload)
      end
      row = SecondaryInterest.new(guardian).detail(params[:id].to_s)
      raise Discourse::NotFound unless row
      render_json_dump(row)
    end
  end
end
