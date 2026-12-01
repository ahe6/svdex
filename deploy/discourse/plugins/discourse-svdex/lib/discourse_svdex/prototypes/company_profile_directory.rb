# frozen_string_literal: true
module DiscourseSvdex
  module Prototypes
    class CompanyProfileDirectory
      PAGE_SIZE = 25
      MONEY = { "svdex_funding" => "total_funding_usd", "svdex_valuation" => "last_valuation_usd", "svdex_aum" => "aum_usd", "svdex_buy_interest" => "buy", "svdex_sell_interest" => "sell" }.freeze
      def initialize(guardian, params)
        @guardian, @params = guardian, params
      end
      def payload
        page = @params[:page].to_s.presence || "0"
        raise Discourse::InvalidParameters.new(:page) unless page.match?(/\A\d{1,4}\z/)
        kind = @params[:kind].presence || "companies"
        raise Discourse::InvalidParameters.new(:kind) unless %w[all companies funds people].include?(kind)
        page = page.to_i
        scope = CompanyProfileRecord.where(kind: kind == "all" ? %w[companies funds] : kind)
        scope = scope.where(listed: true) unless @guardian.is_staff?
        affiliation = @params[:svdex_affiliation].presence
        manager_id = @params[:svdex_manager].presence
        CompanyDirectory.validate_fund_filters!(affiliation, manager_id)
        scope = scope.where(kind: "funds").where("facts @> ?::jsonb", { svdex_affiliated: true }.to_json) if affiliation
        scope = scope.where(id: CompanyProfiles.managed_funds(manager_id, @guardian).reorder(nil).select(:id)) if manager_id
        name = @params[:name].to_s.strip
        match = "%#{CompanyProfileRecord.sanitize_sql_like(name)}%"
        matches = name.empty? ? scope : scope.where("name ILIKE ?", match)
        return people_payload(matches, scope, page) if kind == "people"

        records = matches.select(:id, :name, :kind, :facts).to_a
        screener = @params[:svdex_screener] == "1"
        market = screener ? CompanyMarket.new(@guardian).profiles(records) : listing_facts(records)
        sectors = CompanyDirectory.tag_options("Sectors", @guardian)
        sectors_by_id = sectors.index_by { |tag| tag[:id] }
        entries = records.map do |record|
          { profile: record.slice(:id, :name),
            company: CompanyProfiles.company_data(record, sectors_by_id[record.facts["sector_tag_id"]]).merge(market.fetch(record.id)) }
        end
        MONEY.each do |key, field|
          range = @params[key].presence
          next unless range
          if %w[buy sell].include?(field) && !InterestIndication.totals_visible?(@guardian)
            raise Discourse::InvalidAccess
          end
          raise Discourse::InvalidParameters.new(key) unless range == "undisclosed" || CompanyDirectory::RANGES.key?(range)
          entries.select! do |entry|
            value = %w[buy sell].include?(field) ? entry[:company].dig(:interest_totals, field)&.to_i : entry[:company][field.to_sym]
            if range == "undisclosed"
              value.nil?
            else
              min, max = CompanyDirectory::RANGES.fetch(range)
              multiplier = %w[buy sell].include?(field) ? 100 : 1
              !value.nil? && (!min || value >= min * multiplier) && (!max || value < max * multiplier)
            end
          end
        end
        %w[svdex_sector svdex_stage svdex_location svdex_strategy svdex_open svdex_type].each do |key|
          value = @params[key].presence
          next unless value
          if key == "svdex_open" && !%w[yes no].include?(value)
            raise Discourse::InvalidParameters.new(key)
          end
          value = CompanyDirectory.validate!("strategy_focus", value) if key == "svdex_strategy" && value != "undisclosed"
          matching_values = key == "svdex_stage" ? CompanyDirectory.stage_filter_values(value) : [value]
          entries.select! do |entry|
            company = entry[:company]
            actual = case key
            when "svdex_sector" then company.dig(:sector, :id)&.to_s
            when "svdex_stage" then company[:stage].presence || "undisclosed"
            when "svdex_location" then company[:headquarters_country].presence || "undisclosed"
            when "svdex_strategy" then company[:strategy_focus].presence || "undisclosed"
            when "svdex_type" then company[:kind] == "funds" && value == "fund" ? "fund" : company[:entity_type]
            when "svdex_open" then company[:open_offerings] > 0 ? "yes" : "no"
            end
            matching_values.include?(actual)
          end
        end
        order = @params[:order].presence || (screener ? "svdex_market" : CompanyDirectory.default_order(kind))
        allowed = %w[username svdex_total_funding svdex_last_valuation svdex_aum svdex_buy_interest svdex_sell_interest]
        allowed += %w[svdex_market svdex_market_activity] if screener
        raise Discourse::InvalidParameters.new(:order) unless allowed.include?(order)
        if %w[svdex_buy_interest svdex_sell_interest].include?(order) && !InterestIndication.totals_visible?(@guardian)
          raise Discourse::InvalidAccess
        end
        ascending = @params[:asc].to_s == "true"
        if order == "svdex_market"
          entries.sort_by! do |entry|
            rank = CompanyMarket.rank(entry[:company])
            activity = entry[:company][:market_activity_at] if rank.positive?
            [ascending ? rank : -rank, activity ? -activity.to_f : Float::INFINITY, entry[:profile]["name"].downcase, entry[:profile]["id"]]
          end
        else
          entries.sort! do |a, b|
            av, bv = sort_value(a, order), sort_value(b, order)
            comparison = av.nil? ? (bv.nil? ? 0 : 1) : bv.nil? ? -1 : (ascending ? av <=> bv : bv <=> av)
            comparison.zero? ? a[:profile]["id"] <=> b[:profile]["id"] : comparison
          end
        end
        ids = page_ids(entries, page)
        profiles = load_page(matches, ids).map do |record|
          entry = CompanyProfiles.payload(record, @guardian, include_fund_links: false).slice(:profile, :company)
          entry[:company].merge!(market.fetch(record.id)) if screener
          entry
        end
        { profiles: profiles, total: entries.length, has_more: entries.length > (page + 1) * PAGE_SIZE,
          sectors: sectors, stages: fact_options(scope, "stage"), locations: fact_options(scope, "headquarters_country"),
          strategies: fact_options(scope.where(kind: "funds"), "strategy_focus") }
      end

      def people_payload(matches, scope, page)
        filters = PeopleDirectory.validate_filters!(@params.permit(*PeopleDirectory::FILTER_KEYS).to_h)
        organizations = CompanyProfiles.visible_affiliation_scope(@guardian).includes(:logo_upload).to_a
        affiliations = Hash.new { |rows, id| rows[id] = [] }
        organizations.each do |organization|
          people = Array(organization.facts["profile_key_people"]).uniq { |entry| entry["profile_id"].to_i }
          people.each do |entry|
            affiliations[entry["profile_id"].to_i] << CompanyProfiles.affiliation(organization, entry)
          end
        end
        entries = matches.select(:id, :name, :facts).map do |record|
          { profile: record.slice(:id, :name),
            person: { organizations: affiliations[record.id], role: record.facts["role"], location: record.facts["location"],
                      age: PeopleDirectory.estimated_age(record.facts), net_worth: PeopleDirectory.estimate(record.facts) } }
        end
        ranges = PeopleDirectory.range_filters(filters)
        if ranges.present?
          entries.select! { |entry| PeopleDirectory.matches_ranges?(ranges) { |field| entry[:person][field] } }
        end
        if @params[:svdex_organization].present?
          entries.select! { |entry| entry[:person][:organizations].any? { |org| org[:id].to_s == @params[:svdex_organization].to_s } }
        end
        if @params[:svdex_role].present?
          entries.select! do |entry|
            person = entry[:person]
            PeopleDirectory.current_roles(person[:organizations], person[:role]).include?(@params[:svdex_role])
          end
        end
        entries.select! { |entry| entry[:person][:location] == @params[:svdex_location] } if @params[:svdex_location].present?
        order = @params[:order].presence || "username"
        field = PeopleDirectory::SORT_FIELDS[order]
        raise Discourse::InvalidParameters.new(:order) unless order == "username" || field
        if field
          direction = @params[:asc].to_s == "true" ? 1 : -1
          entries.sort_by! do |entry|
            score = entry.dig(:person, field, :sort_value)
            [score.nil? ? 1 : 0, direction * score.to_i, entry[:profile]["name"].downcase, entry[:profile]["id"]]
          end
        else
          entries.sort_by! { |entry| [entry[:profile]["name"].downcase, entry[:profile]["id"]] }
          entries.reverse! unless @params[:asc].to_s == "true"
        end
        visible_people = scope.pluck(:id, Arel.sql("facts ->> 'role'"))
        affiliated = visible_people.flat_map { |id, _| affiliations[id] }.uniq { |org| org[:id] }.sort_by { |org| org[:name].downcase }
        roles = visible_people.flat_map { |id, role| PeopleDirectory.current_roles(affiliations[id], role) }
        affiliation_urls = PeopleDirectory.past_affiliation_urls(organizations.map { |org| [org.name, org.profile_url] })
        profiles = load_page(matches, page_ids(entries, page)).map do |record|
          CompanyProfiles.person_payload(record, @guardian, affiliations: affiliations[record.id], affiliation_urls: affiliation_urls).slice(:profile, :person)
        end
        { profiles: profiles, total: entries.length, has_more: entries.length > (page + 1) * PAGE_SIZE,
          organizations: affiliated.map { |org| org.slice(:id, :name) }, roles: PeopleDirectory.role_options(roles), locations: fact_options(scope, "location") }
      end

      private

      def listing_facts(records)
        tags = CompanyDirectory.tag_options("Companies", @guardian).pluck(:id)
        tag_ids = records.filter_map { |record| record.facts["company_tag_id"] } & tags
        counts = CompanyDirectory.offering_scope(@guardian).where(closed: false, archived: false)
          .joins(:topic_tags).where(topic_tags: { tag_id: tag_ids }).group("topic_tags.tag_id").distinct.count("topics.id")
        totals = CompanyRelationships.totals(records.map(&:id), @guardian)
        records.to_h do |record|
          [record.id, { open_offerings: counts.fetch(record.facts["company_tag_id"], 0), interest_totals: totals[record.id] }]
        end
      end

      def page_ids(entries, page)
        entries.drop(page * PAGE_SIZE).first(PAGE_SIZE).map { |entry| entry[:profile]["id"] }
      end

      def load_page(scope, ids)
        records = scope.where(id: ids).includes(:official_account, :logo_upload).index_by(&:id)
        ids.filter_map { |id| records[id] }
      end

      def fact_options(scope, key)
        scope.distinct.pluck(Arel.sql("facts ->> #{CompanyProfileRecord.connection.quote(key)}")).filter_map(&:presence).sort
      end

      def sort_value(entry, order)
        return entry[:profile]["name"].downcase if order == "username"
        return entry[:company][:market_activity_at] if order == "svdex_market_activity"
        return entry[:company].dig(:interest_totals, order.delete_prefix("svdex_").delete_suffix("_interest"))&.to_i if order.end_with?("_interest")
        entry[:company][order.delete_prefix("svdex_").concat("_usd").to_sym]
      end
    end
  end
end
