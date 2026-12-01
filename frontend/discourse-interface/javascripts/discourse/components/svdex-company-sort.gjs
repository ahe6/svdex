import Component from "@glimmer/component";
import { action } from "@ember/object";
import { hash } from "@ember/helper";
import ComboBox from "discourse/select-kit/components/combo-box";
import FilterGroup from "./svdex-filter-group.gjs";
import { defaultCompanyOrder } from "../lib/svdex-company-filters";
import { service } from "@ember/service";

const OPTIONS = [
  { id: "svdex_total_funding:desc", name: "Total funding: highest first", field: "svdex_total_funding", asc: null },
  { id: "svdex_total_funding:asc", name: "Total funding: lowest first", field: "svdex_total_funding", asc: true },
  { id: "svdex_last_valuation:desc", name: "Last valuation: highest first", field: "svdex_last_valuation", asc: null },
  { id: "svdex_last_valuation:asc", name: "Last valuation: lowest first", field: "svdex_last_valuation", asc: true },
  { id: "username:asc", name: "Name: A–Z", field: "username", asc: true },
  { id: "username:desc", name: "Name: Z–A", field: "username", asc: null },
];

export default class CompanySort extends Component {
  @service currentUser;
  @service siteSettings;

  get options() { return this.args.options ?? this.companyOptions; }
  get companyOptions() {
    const options = this.args.kind === "funds" ? [
      { id:"svdex_aum:desc", name:"AUM: highest first", field:"svdex_aum", asc:null },
      { id:"svdex_aum:asc", name:"AUM: lowest first", field:"svdex_aum", asc:true },
      ...OPTIONS.filter(option => option.field === "username"),
    ] : OPTIONS;
    if (!this.args.screener) return options;
    const fund = this.args.kind === "funds";
    const market = fund ? [] : [{ id: "svdex_market:desc", name: "Deal availability", field: "svdex_market", asc: null }];
    const interestVisible = this.siteSettings.svdex_interest_enabled &&
      (this.siteSettings.svdex_interest_public_totals || (this.currentUser?.staff && this.siteSettings.svdex_interest_staff_preview));
    if (interestVisible) {
      const sides = fund ? [["buy", "Buy interest"]] : [["buy", "Buy interest"], ["sell", "Sell interest"]];
      for (const [side, label] of sides) {
        const field = `svdex_${side}_interest`;
        market.push(
          { id: `${field}:desc`, name: `${label}: highest first`, field, asc: null },
          { id: `${field}:asc`, name: `${label}: lowest first`, field, asc: true }
        );
      }
    }
    return [
      ...market,
      ...options,
      { id: "svdex_market_activity:desc", name: "Activity: newest first", field: "svdex_market_activity", asc: null },
      { id: "svdex_market_activity:asc", name: "Activity: oldest first", field: "svdex_market_activity", asc: true },
    ];
  }
  get value() { return `${this.args.order || this.args.defaultOrder || defaultCompanyOrder(this.args.kind)}:${this.args.asc ? "asc" : "desc"}`; }
  @action changeSort(value) {
    const option = this.options.find(item => item.id === value);
    if (option) this.args.onChange(option.field, option.asc);
  }
  <template>
    <FilterGroup @label="Sort by">
      <ComboBox @content={{this.options}} @value={{this.value}} @onChange={{this.changeSort}}
        @options={{hash filterable=false headerAriaLabel="Sort by"}} />
    </FilterGroup>
  </template>
}
