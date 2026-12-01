import Service, { service } from "@ember/service";
import { getOwner } from "@ember/owner";
import { action } from "@ember/object";
import { schedule } from "@ember/runloop";
import { tracked } from "@glimmer/tracking";
import { wantsNewWindow } from "discourse/lib/intercept-click";
import { directorySnapshot } from "../lib/svdex-directory-history";
import { isUpdatesFeed } from "../lib/svdex-feed-views";

const RETURN_ENTRY = Symbol("svdex-browse-return");
const fundDirectories = new Set(["funds", "independent-funds"]);
const companyDirectories = new Set(["companies", "independent-companies", ...fundDirectories]);
const peopleDirectories = new Set(["people", "independent-people"]);
const pathname = url => url?.split(/[?#]/, 1)[0];
const opensHere = event => !wantsNewWindow(event) && !event.altKey;

export default class BrowseReturn extends Service {
  @service router;
  @service historyStore;
  @tracked link;
  companyReturns = new WeakMap();
  pendingOffering;
  returning;

  constructor() {
    super(...arguments);
    this.router.on("routeWillChange", this, this.rememberCompany);
    this.router.on("routeDidChange", this, this.updateLink);
  }

  willDestroy() {
    this.router.off("routeWillChange", this, this.rememberCompany);
    this.router.off("routeDidChange", this, this.updateLink);
    super.willDestroy();
  }

  updateLink(transition) {
    if (transition.isAborted) return;
    const current = pathname(this.router.currentURL);
    const pending = this.companyReturns.get(transition) || this.pendingOffering;
    if (this.returning && this.returning.url === this.router.currentURL) {
      this.link = this.returning.parent;
    } else if (this.historyStore.isPoppedState) {
      this.link = this.historyStore.get(RETURN_ENTRY);
    } else if (pending?.detail === current) {
      this.link = pending;
    } else if (this.link?.detail !== current) {
      this.link = null;
    }
    this.historyStore.set(RETURN_ENTRY, this.link);
    this.pendingOffering = null;
  }

  rememberCompany(transition) {
    const { from, to } = transition;
    const url = this.router.currentURL;
    if (!url || !from || !["independent-company", "independent-fund"].includes(to?.name) || !to.params.slug) return;
    const detail = pathname(this.router.urlFor(to.name, to.params.slug));
    if (pathname(url) === detail) return;

    const route = from.name;
    const fromCompanies = companyDirectories.has(route);
    const fromPeople = peopleDirectories.has(route);
    const directory = (fromCompanies || fromPeople) ?
      directorySnapshot(getOwner(this).lookup(`controller:${route}`), route) : undefined;
    let label = "Back";
    if (fundDirectories.has(route)) label = "Back to funds";
    else if (fromCompanies) label = "Back to companies";
    else if (fromPeople) label = "Back to people";
    else if (route === "independent-person" || route.startsWith("user.")) label = "Back to profile";
    else if (isUpdatesFeed({ routeName: route, query: from.queryParams })) label = "Back to feed";
    else if (route.startsWith("topic.")) label = "Back to post";
    else if (route === "securities-interest") label = "Back to offering";
    else if (route === "independent-company") label = "Back to company";
    this.companyReturns.set(transition, { url, detail, label, directory, parent: this.link });
  }

  @action rememberOffering(list, scoped, event) {
    if (!opensHere(event)) return;
    const section = event.currentTarget.closest(".svdex-securities-directory");
    this.pendingOffering = {
      url: this.router.currentURL,
      detail: event.currentTarget.pathname,
      label: this.router.currentRouteName === "my-listings" ? "Back to my listings" : "Back to offerings",
      offeringList: {
        scoped: Boolean(scoped),
        count: list?.topics?.length || 0,
        top: window.scrollY,
        left: section.querySelector(".svdex-offerings-scroll").scrollLeft,
      },
      parent: this.link,
    };
  }

  @action returnToOrigin(event) {
    if (!this.link || !opensHere(event)) return;
    event.preventDefault();
    const destination = this.link;
    this.returning = destination;
    const clear = () => {
      if (this.returning === destination) this.returning = null;
    };
    return this.router.transitionTo(destination.url).then(
      () => schedule("afterRender", () => requestAnimationFrame(clear)),
      clear,
    );
  }
}
