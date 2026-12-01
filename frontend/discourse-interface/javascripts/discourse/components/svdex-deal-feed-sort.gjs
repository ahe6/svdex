import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import FilterFacet from "./svdex-filter-facet.gjs";

const VALUATION_ORDER = "svdex_offering_valuation";
const FEED_CHOICES = [
  { id: "created", name: "Newest" },
  { id: "activity", name: "Recently active" },
];
const OFFERING_CHOICES = [
  { id: "created", name: "Newest listings" },
  { id: "valuation_desc", name: "Highest valuation" },
  { id: "valuation_asc", name: "Lowest valuation" },
];

export default class DealFeedSort extends Component {
  @service router;

  get choices() { return this.args.offerings ? OFFERING_CHOICES : FEED_CHOICES; }

  get order() {
    const { order, ascending } = this.router.currentRoute?.queryParams || {};
    if (order === VALUATION_ORDER) return String(ascending) === "true" ? "valuation_asc" : "valuation_desc";
    if (order === "activity") return "activity";
    return "created";
  }

  @action change(order) {
    const url = new URL(this.router.currentURL, window.location.origin);
    url.searchParams.delete("page");
    url.searchParams.delete("ascending");
    if (order === "valuation_asc" || order === "valuation_desc") {
      url.searchParams.set("order", VALUATION_ORDER);
      if (order === "valuation_asc") url.searchParams.set("ascending", "true");
    } else {
      url.searchParams.set("order", order);
    }
    this.router.transitionTo(`${url.pathname}${url.search}`);
  }

  <template>
    <FilterFacet @label="Sort by" @choices={{this.choices}} @value={{this.order}} @onChange={{this.change}} @required={{true}} />
  </template>
}
