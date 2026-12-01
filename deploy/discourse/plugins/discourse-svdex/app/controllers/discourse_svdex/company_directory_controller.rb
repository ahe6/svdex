# frozen_string_literal: true
module DiscourseSvdex
  class CompanyDirectoryController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: :page

    def page
      raise Discourse::InvalidAccess unless SiteSetting.enable_user_directory?
      render "default/empty"
    end

    def index
      raise Discourse::InvalidAccess unless SiteSetting.enable_user_directory?
      page = fetch_int_from_params(:page, default: 0, max: DirectoryItemsQuery::PAGE_LIMIT)
      limit = fetch_limit_from_params(default: DirectoryItemsQuery::PAGE_SIZE, max: DirectoryItemsQuery::PAGE_SIZE)
      filters = CompanyDirectory.validate_filters!(params.permit(*CompanyDirectory::FILTER_KEYS).to_h)
      if filters["svdex_sector"] && CompanyDirectory.tag_options("Sectors", guardian).none? { |tag| tag[:id] == filters["svdex_sector"] }
        raise Discourse::InvalidParameters.new(:svdex_sector)
      end
      kind = params[:kind].presence || "companies"
      raise Discourse::InvalidParameters.new(:kind) unless %w[all companies funds].include?(kind)
      filters["kind"] = kind
      screener = params[:svdex_screener] == "1"
      orders = %w[username svdex_total_funding svdex_last_valuation svdex_fund_size svdex_aum svdex_buy_interest svdex_sell_interest]
      orders += %w[svdex_market svdex_market_activity] if screener
      order = orders.include?(params[:order]) ? params[:order] : (screener ? "svdex_market" : CompanyDirectory.default_order(kind))
      result = DirectoryItemsQuery.new(user: current_user, guardian: guardian).call(
        period_type: DirectoryItem.period_types[:all], group_name: SiteSetting.svdex_companies_group_name,
        name: params[:name], order: order, ascending: params[:asc].present?,
        page: page, limit: limit, prioritize_user: false, svdex_catalog: "companies", svdex_filters: filters, svdex_screener: screener,
      )
      more = params.permit(:kind, :name, :order, :asc, :svdex_screener, *CompanyDirectory::FILTER_KEYS).to_h.merge(page: page + 1, limit: limit)
      render_json_dump(
        directory_items: serialize_data(result.items, DirectoryItemSerializer, attributes: result.active_column_names),
        meta: {
          last_updated_at: result.last_updated_at,
          total_rows_directory_items: result.total,
          load_more_directory_items: "/listings/company-directory.json?#{more.to_query}",
          sectors: CompanyDirectory.tag_options("Sectors", guardian),
          stages: CompanyDirectory::STAGES,
          locations: CompanyDirectory.location_options(guardian),
          strategies: CompanyDirectory.public_fact_options(guardian, "strategy_focus", kind: "funds"),
        },
      )
    rescue DirectoryItemsQuery::GroupNotFound
      raise Discourse::InvalidParameters.new(:group)
    end

    def profile
      guardian.ensure_public_can_see_profiles!
      user = User.find_by_username(params[:username])
      raise Discourse::NotFound unless user && CompanyDirectory.company?(user) && guardian.can_see_profile?(user)
      guardian.ensure_can_see_group_and_members!(Group.find_by!(name: SiteSetting.svdex_companies_group_name))
      CompanyDirectory.populate([user], guardian)
      company = user.svdex_company_directory_details
      if company[:kind] == "funds"
        company[:fund_managers] = CompanyDirectory.fund_manager_references(user, guardian)
      elsif CompanyDirectory.managed_fund_account_ids(user.id, guardian).any?
        company[:managed_funds_url] = "/fund-directory?svdex_manager=#{user.id}"
      end
      topics = company[:company_tag] ? CompanyDirectory.offering_scope(guardian).joins(:tags).where(tags: { id: company[:company_tag][:id] }).order(created_at: :desc).limit(6) : []
      render_json_dump(company: company, offerings: topics.map { |topic| CompanyDirectory.topic_summary(topic) },
        **CompanyDirectory.recent_updates(company[:company_tag], guardian))
    end
  end
end
