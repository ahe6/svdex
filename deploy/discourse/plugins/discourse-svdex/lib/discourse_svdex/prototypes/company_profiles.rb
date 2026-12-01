# frozen_string_literal: true
# Local feasibility spike. No production migration, route or account conversion.
module DiscourseSvdex
  module Prototypes
    class CompanyProfileRecord < ActiveRecord::Base
      self.table_name = "svdex_company_profile_records"
      belongs_to :official_account, class_name: "User", optional: true
      belongs_to :logo_upload, class_name: "Upload", optional: true
      has_many :upload_references, as: :target, dependent: :destroy
      after_save do
        UploadReference.ensure_exist!(upload_ids: [logo_upload_id], target: self) if saved_change_to_logo_upload_id?
      end
      validates :name, presence: true, length: { maximum: 120 }
      validates :summary, length: { maximum: 180 }
      validates :kind, inclusion: { in: %w[companies funds people] }
      def profile_url
        "/#{kind == 'funds' ? 'fund' : kind == 'people' ? 'person' : 'company'}/#{slug}"
      end
      def api_path
        "/#{kind == 'funds' ? 'fund' : kind == 'people' ? 'person' : 'company'}-profiles/#{slug}"
      end
      validates :slug, presence: true, uniqueness: { scope: :kind }, format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
    end

    module CompanyProfiles
      REFERENCE_FACTS = %w[key_people related_entities].freeze
      FACTS = %w[total_funding_usd last_valuation_usd sector_tag_id company_tag_id stage headquarters_country].freeze
      FUND_FACTS = %w[aum_usd strategy_focus vintage_year fund_life fund_domicile entity_type manager_name svdex_affiliated].freeze
      PERSON_FACTS = %w[topic_tag_id role focus location past_affiliations birth_year birth_year_source net_worth net_worth_source net_worth_date net_worth_basis].freeze
      def self.ensure_local!
        raise Discourse::NotFound unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
      end
      def self.setup!
        ensure_local!
        connection = ActiveRecord::Base.connection
        raise "Run the independent profiles schema migration before using this fixture" unless
          connection.column_exists?(CompanyProfileRecord.table_name, :legacy_user_id)
        CompanyProfileRecord.reset_column_information
      end
    end

    class CompanyProfilesController < ::ApplicationController
      requires_plugin PLUGIN_NAME
      before_action do
        CompanyProfiles.ensure_local!
        response.headers["Cache-Control"] = "private, no-store" if guardian.is_staff?
        raise Discourse::NotFound unless ActiveRecord::Base.connection.data_source_exists?(CompanyProfileRecord.table_name)
      end
      before_action :ensure_staff, only: %i[update discovery update_discovery]
      skip_before_action :check_xhr, only: %i[page directory]
      def page
        profile!
        render "default/empty"
      end
      def show
        render_json_dump(payload(profile!))
      end
      def index
        render_json_dump(CompanyProfileDirectory.new(guardian, params.merge(kind: params[:kind] == "all" ? "all" : profile_kind)).payload)
      end
      def directory
        render "default/empty"
      end
      def discovery
        render_json_dump(CompanyRelationships.discovery_payload(profile!))
      end
      def update_discovery
        record = profile!
        CompanyRelationships.record_discovery!(record, current_user, params.require(:discovery).permit(:provenance, :status, :contributor, :listed_at, :reason).to_h)
        render_json_dump(CompanyRelationships.discovery_payload(record))
      end
      def suggest
        raise Discourse::InvalidAccess unless current_user
        response.headers["Cache-Control"] = "private, no-store"
        RateLimiter.new(current_user, "svdex-company-correction", 5, 1.hour).performed!
        record = profile!
        values = params.require(:suggestion).permit(:revision, :name, :summary, :total_funding_usd, :last_valuation_usd, :as_of, :source_url, :reason).to_h
        topic = CompanyCatalog.suggest!(record, current_user, values)
        render_json_dump(url: topic.relative_url)
      rescue CatalogDocument::Invalid => error
        raise Discourse::InvalidParameters.new(error.message)
      end
      def update
        record = profile!
        allowed = record.kind == "people" ? CompanyProfiles::PERSON_FACTS : CompanyProfiles::FACTS + CompanyProfiles::FUND_FACTS
        data = params.require(:profile).permit(:name, :summary, :description, :official_username,
          facts: allowed, key_people: %i[profile_id role], manager_ids: []).to_h
        record.with_lock do
          if record.catalog_key.present? && (record.kind != "companies" ? data.except("official_username").any? : (data.key?("name") || data.key?("summary") || data.key?("description") || data.fetch("facts", {}).keys.any? { |key| CompanyCatalog::FACTS.include?(key) }))
            raise Discourse::InvalidParameters.new("Submit a correction for reviewed company facts")
          end
          record.name = data["name"] if data.key?("name")
          record.summary = data["summary"] if data.key?("summary")
          if data.key?("official_username")
            account = User.find_by_username(data["official_username"].to_s.strip) if data["official_username"].present?
            raise Discourse::InvalidParameters.new(:official_username) if data["official_username"].present? && (!account&.active? || account.staged?)
            record.official_account = account
          end
          facts = (data["facts"] || {}).to_h do |key, value|
            if record.kind == "people" && key == "topic_tag_id"
              [key, CompanyDirectory.validate!("company_tag_id", value)]
            elsif record.kind == "people"
              raise Discourse::InvalidParameters.new(key) unless value.nil? || value.is_a?(String) && value.length <= 1000 && !value.match?(/[\u0000-\u0008]/)
              [key, value.to_s.strip.presence]
            else
              [key, CompanyDirectory.validate!(key, value)]
            end
          end
          if record.kind == "people" && facts.keys.any? { |key| key.start_with?("net_worth") }
            if facts["net_worth"].present?
              facts["net_worth"] = PeopleDirectory.net_worth_value(facts["net_worth"])&.fetch(:value)
              raise Discourse::InvalidParameters.new("Use a USD amount or a supported band") unless facts["net_worth"]
            end
            merged = record.facts.merge(facts)
            if merged.slice(*CompanyProfiles::PERSON_FACTS.grep(/^net_worth/)).values.any?(&:present?) && PeopleDirectory.estimate(merged).nil?
              raise Discourse::InvalidParameters.new("Net worth needs a public HTTPS source, date and basis")
            end
          end
          if record.kind == "people" && (facts.key?("birth_year") || facts.key?("birth_year_source"))
            merged = record.facts.merge(facts)
            if merged.values_at("birth_year", "birth_year_source").any?(&:present?) && PeopleDirectory.estimated_age(merged).nil?
              raise Discourse::InvalidParameters.new("Birth year needs a valid year and a public HTTPS source")
            end
          end
          { "sector_tag_id" => "Sectors", "company_tag_id" => "Companies", "topic_tag_id" => "People" }.each do |key, group|
            if facts[key] && CompanyDirectory.tag_options(group, guardian).none? { |tag| tag[:id] == facts[key] }
              raise Discourse::InvalidParameters.new(key)
            end
          end
          if data.key?("description")
            description = data["description"]
            unless description.nil? || description.is_a?(String) && description.length <= 2400 && !description.match?(/[\u0000-\u0008]/)
              raise Discourse::InvalidParameters.new(:description)
            end
            facts["description"] = description.to_s.strip.presence
          end
          if data.key?("key_people")
            raise Discourse::InvalidParameters.new(:key_people) unless %w[companies funds].include?(record.kind) && record.catalog_key.blank?
            people = CompanyProfiles.validate_key_people!(data["key_people"])
            legacy = Array(record.facts["profile_key_people"]).select { |entry| entry.is_a?(Hash) && entry["profile_id"].blank? }
            facts["profile_key_people"] = people + legacy
          end
          if data.key?("manager_ids")
            raise Discourse::InvalidParameters.new(:manager_ids) unless record.kind == "funds"
            managers = CompanyProfiles.validate_managers!(data["manager_ids"])
            others = Array(record.facts["profile_related_entities"]).reject do |entry|
              entry.is_a?(Hash) && entry["role"] == "Manager" && entry["profile_id"].present?
            end
            facts["profile_related_entities"] = others + managers
          end
          record.facts = record.facts.merge(facts)
          raise Discourse::InvalidParameters.new(:profile) unless record.save
          StaffActionLogger.new(current_user).log_custom("svdex_company_profile_details", profile_id: record.id, fields: data.keys.join(", "))
        end
        render_json_dump(payload(record))
      end
      def profile!
        record = CompanyProfileRecord.find_by!(slug: params[:slug], kind: profile_kind)
        raise Discourse::NotFound unless record.listed || guardian.is_staff?
        record
      end
      def payload(record)
        CompanyProfiles.payload(record, guardian)
      end
      def profile_kind
        kind = params[:kind].presence || "companies"
        raise Discourse::InvalidParameters.new(:kind) unless %w[companies funds people].include?(kind)
        kind
      end
    end
    module CompanyProfiles
      def self.validate_managers!(entries)
        unless entries.is_a?(Array) && entries.length <= 20 && entries.all? { |id| id.to_s.match?(/\A[1-9]\d{0,14}\z/) }
          raise Discourse::InvalidParameters.new(:manager_ids)
        end
        ids = entries.map(&:to_i).uniq
        unless CompanyProfileRecord.where(kind: "companies", id: ids).count == ids.length
          raise Discourse::InvalidParameters.new(:manager_ids)
        end
        ids.map { |id| { "profile_id" => id, "role" => "Manager" } }
      end

      def self.managed_funds(manager_id, guardian)
        scope = visible_affiliation_scope(guardian)
        manager = scope.find_by(kind: "companies", id: manager_id)
        return scope.none unless manager

        funds = scope.where(kind: "funds")
        native = funds.where("facts -> 'profile_related_entities' @> ?::jsonb", [{ profile_id: manager.id, role: "Manager" }].to_json)
        native.or(funds.where("facts -> 'manager_companies' @> ?::jsonb", [manager.slug].to_json))
      end

      def self.fund_managers(record, guardian)
        ids = Array(record.facts["profile_related_entities"]).filter_map do |entry|
          entry["profile_id"] if entry.is_a?(Hash) && entry["role"] == "Manager"
        end
        companies = visible_affiliation_scope(guardian).where(kind: "companies")
        companies.where(id: ids).or(companies.where(slug: Array(record.facts["manager_companies"])))
          .map { |manager| { id: manager.id, name: manager.name, url: manager.profile_url } }
      end

      def self.validate_key_people!(entries)
        raise Discourse::InvalidParameters.new(:key_people) unless entries.is_a?(Array) && entries.size <= 50
        people = entries.map do |entry|
          id = entry["profile_id"].to_s
          role = entry["role"].to_s.strip
          unless id.match?(/\A[1-9]\d{0,14}\z/) && role.length <= 120 && !role.match?(/[[:cntrl:]]/)
            raise Discourse::InvalidParameters.new(:key_people)
          end
          { "profile_id" => id.to_i, "role" => role.presence }
        end
        ids = people.pluck("profile_id")
        unless ids.uniq.size == ids.size && CompanyProfileRecord.where(kind: "people", id: ids).count == ids.size
          raise Discourse::InvalidParameters.new(:key_people)
        end
        people
      end

      def self.payload(record, guardian, include_fund_links: true)
        return person_payload(record, guardian) if record.kind == "people"
        account = record.official_account
        visible_account = account && account.active? && !account.staged? && guardian.public_can_see_profiles? && guardian.can_see_profile?(account)
        tag = CompanyDirectory.tag_options("Companies", guardian).find { |item| item[:id] == record.facts["company_tag_id"] }
        sector = CompanyDirectory.tag_options("Sectors", guardian).find { |item| item[:id] == record.facts["sector_tag_id"] }
        offerings = tag ? CompanyDirectory.offering_scope(guardian).joins(:tags).where(tags: { id: tag[:id] }).distinct : Topic.none
        base = tag ? "/tags#{Category.find(SiteSetting.svdex_listings_category_id).url}/#{tag[:slug]}/#{tag[:id]}" : nil
        company = company_data(record, sector).merge(key_people: references(record, "profile_key_people", guardian), related_entities: references(record, "profile_related_entities", guardian),
          open_offerings: offerings.where(closed: false, archived: false).count, offerings_url: base, open_offerings_url: base && "#{base}?svdex_active=1")
        if include_fund_links
          if record.kind == "funds"
            company[:fund_managers] = fund_managers(record, guardian)
          elsif managed_funds(record.id, guardian).exists?
            company[:managed_funds_url] = "#{record.profile_url}?view=funds"
          end
        end
        company[:interest_totals] = CompanyRelationships.totals([record.id], guardian)[record.id] if InterestIndication.totals_visible?(guardian)
        result = { profile: identity(record), description: record.facts["description"], topics_url: related_topics_url(record, guardian), company: company,
          discovery: CompanyRelationships.credit(record, guardian), interest_endpoint: "/company-profile-interests/#{record.id}",
          offerings: offerings.order(created_at: :desc).limit(6).map { |topic| CompanyDirectory.topic_summary(topic) },
          **CompanyDirectory.recent_updates(tag, guardian) }
        if visible_account
          result[:account] = { id: account.id, username: account.username, name: account.name, activity_url: "/u/#{account.username_lower}/activity" }
        end
        result[:correction] = { revision: record.catalog_revision, financials: record.catalog_document["financials"] } if CompanyCatalog.managed?(record)
        if guardian.is_staff? && include_fund_links
          result[:editor] = { facts: record.facts, official_username: account&.username, catalog_document: record.catalog_document, catalog_revision: record.catalog_revision }
          if %w[companies funds].include?(record.kind) && record.catalog_key.blank?
            ids = Array(record.facts["profile_key_people"]).filter_map { |entry| entry["profile_id"] if entry.is_a?(Hash) }
            people = CompanyProfileRecord.where(kind: "people")
            result[:editor][:people] = people.where(listed: true).or(people.where(id: ids)).order(:name)
              .pluck(:id, :name).map { |id, name| { id: id, name: name } }
            if record.kind == "companies"
              result[:editor][:sectors] = CompanyDirectory.tag_options("Sectors", guardian)
              result[:editor][:stages] = CompanyDirectory::STAGES.map { |stage| { id: stage, name: stage } }
            end
          end
          if record.kind == "funds" && record.catalog_key.blank?
            companies = CompanyProfileRecord.where(kind: "companies")
            linked_ids = company[:fund_managers].pluck(:id)
            result[:editor][:managers] = companies.where(listed: true).or(companies.where(id: linked_ids)).order(:name)
              .pluck(:id, :name).map { |id, name| { id: id, name: name } }
          end
        end
        result
      end

      def self.company_data(record, sector)
        record.facts.except("description", "sector_tag_id", "company_tag_id", *REFERENCE_FACTS, "profile_key_people", "profile_related_entities", "manager_companies")
          .symbolize_keys.merge(kind: record.kind, entity_type: record.facts["entity_type"].presence || (record.kind == "funds" ? "fund" : "company"), sector: sector)
      end
      def self.related_topics_url(record, guardian)
        group = record.kind == "people" ? "People" : "Companies"
        key = record.kind == "people" ? "topic_tag_id" : "company_tag_id"
        CompanyDirectory.tag_options(group, guardian).find { |tag| tag[:id] == record.facts[key] }&.fetch(:url)
      end
      # Collapse the legacy account alias only when staff explicitly linked it
      # or assigned the same unique company tag to both directory identities.
      def self.canonical_for_account(account, kind)
        scope = CompanyProfileRecord.where(kind: kind, listed: true)
        linked = scope.where(official_account_id: account.id).limit(2).to_a
        return linked.one? ? linked.first : nil if linked.present?
        return if kind == "people"
        tag_id = account.custom_fields[CompanyDirectory::FIELDS.fetch("company_tag_id")]
        return if tag_id.blank?
        tagged = scope.where(official_account_id: nil).where("facts ->> 'company_tag_id' = ?", tag_id.to_s).limit(2).to_a
        tagged.first if tagged.one?
      end

      def self.identity(record)
        record.slice(:id, :slug, :name, :summary, :kind, :listed).merge(url: record.profile_url, api_path: record.api_path,
          logo_template: record.logo_upload&.url || User.default_template(record.slug), catalog_managed: CompanyCatalog.managed?(record), content_managed: record.catalog_key.present?, content_edit_url: record.catalog_key.present? ? "https://github.com/ahe6/svdex/edit/main/directory/#{record.kind}/#{record.slug}.json" : nil)
      end
      def self.references(record, key, guardian)
        Array(record.facts[key]).filter_map do |entry|
          next unless entry.is_a?(Hash)
          if entry["profile_id"].blank?
            next entry.slice("name", "role", "url").symbolize_keys if entry["name"].present?
            next
          end
          target = CompanyProfileRecord.find_by(id: entry["profile_id"])
          next unless CompanyRelationships.visible?(target, guardian)
          { id: target.id, name: target.name, url: target.profile_url, role: entry["role"].presence,
            avatar_template: target.logo_upload&.url || User.default_template(target.slug) }
        end
      end
      def self.visible_affiliation_scope(guardian)
        scope = CompanyProfileRecord.where(kind: %w[companies funds]).order(:name)
        guardian.is_staff? ? scope : scope.where(listed: true)
      end

      def self.person_payload(record, guardian, affiliations: nil, affiliation_urls: nil)
        unless affiliations && affiliation_urls
          organizations = visible_affiliation_scope(guardian).includes(:logo_upload).to_a
          affiliations = organizations.filter_map do |organization|
            entry = Array(organization.facts["profile_key_people"]).find { |item| item["profile_id"].to_i == record.id }
            affiliation(organization, entry) if entry
          end
          affiliation_urls = PeopleDirectory.past_affiliation_urls(organizations.map { |org| [org.name, org.profile_url] })
        end
        past = PeopleDirectory.past_affiliations(record.facts["past_affiliations"])
        data = { profile: identity(record), description: record.facts["description"], topics_url: related_topics_url(record, guardian), person: record.facts.slice("role", "focus", "location").symbolize_keys.merge(
          background: record.summary, organizations: affiliations,
          past_affiliations: past, past_affiliation_entries: PeopleDirectory.past_affiliation_entries(past, affiliation_urls),
          age: PeopleDirectory.estimated_age(record.facts),
          net_worth: PeopleDirectory.estimate(record.facts)),
          discovery: CompanyRelationships.credit(record, guardian) }
        account = record.official_account
        if account && account.active? && !account.staged? && guardian.public_can_see_profiles? && guardian.can_see_profile?(account)
          data[:profile][:logo_template] = account.avatar_template unless record.logo_upload_id
          data[:account] = { id: account.id, username: account.username, profile_url: account.relative_url,
            activity_url: "/u/#{account.username_lower}/activity" }
          data[:account][:chat_username] = account.username if ListingConversations.can_message?(account, guardian)
        end
        data[:editor] = { facts: record.facts, official_username: account&.username } if guardian.is_staff?
        data
      end

      def self.affiliation(organization, entry)
        { id: organization.id, name: organization.name, url: organization.profile_url, role: entry["role"].presence,
          avatar_template: organization.logo_upload&.url || User.default_template(organization.slug) }
      end
    end
  end
end
