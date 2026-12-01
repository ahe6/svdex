import { COMPANY_FILTER_KEYS, screenerOrder } from "../lib/svdex-company-filters";
import UsersRoute from "discourse/routes/users";
import { restoreDirectory } from "../lib/svdex-directory-history";

export default class CompaniesRoute extends UsersRoute {
  defaultKind = "all";
  queryParams = { ...this.queryParams, kind: { refreshModel: true }, ...Object.fromEntries(COMPANY_FILTER_KEYS.map(key => [key, { refreshModel: true }])) };
  resetController(controller, exiting) {
    super.resetController(...arguments);
    if (exiting) {
      controller.set("kind", this.defaultKind);
      controller.clearCompanyFilters();
    }
  }
  titleToken() { return "Companies"; }
  setupController(controller, model) {
    if (!restoreDirectory(this, controller, model.columns)) return super.setupController(controller, model);
  }
  async model(params) {
    return super.model({ ...params,
      group: this.siteSettings.svdex_companies_group_name,
      order: screenerOrder(params.order),
    });
  }
}
