import UsersRoute from "discourse/routes/users";
import { PEOPLE_FILTER_KEYS } from "../lib/svdex-people-filters";
import { restoreDirectory } from "../lib/svdex-directory-history";

export default class PeopleRoute extends UsersRoute {
  queryParams = {
    ...this.queryParams,
    ...Object.fromEntries(PEOPLE_FILTER_KEYS.map(key => [key, { refreshModel: true }])),
  };
  resetController(controller, exiting) {
    super.resetController(...arguments);
    if (exiting) controller.clearFilters();
  }
  titleToken() { return "People"; }
  setupController(controller, model) {
    if (!restoreDirectory(this, controller, model.columns)) return super.setupController(controller, model);
  }
  model(params) {
    return { params: { ...params, period: "all", group: this.siteSettings.svdex_people_group_name,
      order: params.order || "username", asc: params.order ? params.asc : (params.asc ?? true) }, columns: [] };
  }
}
