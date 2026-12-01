import { withPluginApi } from "discourse/lib/plugin-api";
import { addDiscoveryQueryParam } from "discourse/controllers/discovery/list";

export default {
  name: "svdex-company-search-query",
  before: "inject-discourse-objects",
  initialize() {
    withPluginApi(api => {
      if (api.container.lookup("service:site-settings").svdex_listings_category_id === undefined) return;
      ["svdex_deal_type", "svdex_company", "svdex_valuation", "svdex_exemption", "svdex_security", "svdex_active", "svdex_view", "svdex_interest_side", "svdex_type", "svdex_affiliation", "svdex_manager", "svdex_event_location"].forEach(key => addDiscoveryQueryParam(key, { replace: false, refreshModel: true }));
    });
  },
};
