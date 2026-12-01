import { service } from "@ember/service";
import { computed } from "@ember/object";
import CategoriesController from "discourse/controllers/discovery/categories";

export default class OverviewController extends CategoriesController {
  @service siteSettings;
  @computed
  get isCategoriesRoute() { return this.router.currentRouteName === "discovery.overview"; }
  get directoryCategories() {
    return (this.model.content || []).filter(category =>
      category.slug !== "secondaries"
    );
  }
}
