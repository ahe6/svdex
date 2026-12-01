import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DiscourseURL from "discourse/lib/url";
import DiscourseRoute from "discourse/routes/discourse";

export default class SecuritiesInterestRoute extends DiscourseRoute {
  @service router;

  queryParams = { view: { refreshModel: true } };

  resetController(controller, isExiting) {
    super.resetController(...arguments);
    if (isExiting) controller.view = "offerings";
  }

  titleToken() { return this.currentModel?.name || "Securities"; }
  async model({ id, view }) {
    const offering = await ajax(`/securities-activity/${encodeURIComponent(id)}.json`);
    if (!offering.offering) return offering;

    if (view === "updates" && offering.updates_url) {
      offering.updatesList = await this.store.findFiltered("topicList", {
        filter: `${offering.updates_url.slice(1)}/l/latest`,
        params: { order: "created" },
      });
    }

    return offering;
  }

  redirect(model, transition) {
    if (!/^(profile|account)-\d+$/.test(model.id) || !model.profile_url) return;

    const anchor = transition._discourse_anchor || window.location.hash.slice(1);
    const fragment = ["bids", "asks"].includes(anchor) ? `#${anchor}` : "";
    return this.router.replaceWith(model.profile_url).then(() => {
      if (fragment) DiscourseURL.routeTo(fragment);
    });
  }
}
