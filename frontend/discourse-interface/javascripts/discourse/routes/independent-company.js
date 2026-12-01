import DiscourseRoute from "discourse/routes/discourse";
import { ajax } from "discourse/lib/ajax";
export default class IndependentCompanyRoute extends DiscourseRoute {
  profileCollection = "company-profiles";
  profileLabel = "Company";
  queryParams = { view: { refreshModel: true } };

  resetController(controller, isExiting) {
    super.resetController(...arguments);
    if (isExiting) controller.view = "company";
  }

  async model({ slug, view }) {
    const company = await ajax(`/${this.profileCollection}/${encodeURIComponent(slug)}.json`);
    const path = view === "offerings" ? company.company.offerings_url : view === "updates" ? company.updates_url : null;
    if (path) {
      company.topicList = await this.store.findFiltered("topicList", {
        filter: `${path.slice(1)}/l/latest`,
        params: { order: "created" },
      });
    }
    return company;
  }
  titleToken() { return this.currentModel?.profile.name || this.profileLabel; }
}
