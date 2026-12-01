import { service } from "@ember/service";
import DiscourseRoute from "discourse/routes/discourse";

export default class MyListingsRoute extends DiscourseRoute {
  @service router;

  beforeModel() {
    if (!this.currentUser) return this.router.replaceWith("login");
  }

  titleToken() { return "My Listings"; }
}
