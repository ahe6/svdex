import { service } from "@ember/service";
import Component from "@glimmer/component";
import { fn, get } from "@ember/helper";
import { action } from "@ember/object";
import CompanySort from "./svdex-company-sort.gjs";
import FilterFacet from "./svdex-filter-facet.gjs";
import { COMPANY_FILTER_KEYS, MONEY_RANGES, OPEN_OFFERING_OPTIONS } from "../lib/svdex-company-filters";
import DButton from "discourse/ui-kit/d-button";
import FilterGroup from "./svdex-filter-group.gjs";

const ENTITY_TYPES = [
  { id: "company", name: "Company" },
  { id: "fund_manager", name: "Fund manager" },
  { id: "fund", name: "Fund vehicle" },
  { id: "spv", name: "SPV" },
];

export default class CompanyFilterFields extends Component {
  @service siteSettings;
  @service currentUser;
  @service site;
  get stageFirst() { return this.site.mobileView && this.args.controller.screener && !this.args.controller.isFund; }

  get values() {
    const controller = this.args.controller;
    const values = Object.fromEntries(COMPANY_FILTER_KEYS.map(key => [key, controller[key]]));
    return { ...values, svdex_sector: Number(controller.svdex_sector) || null };
  }
  @action change(key, value) { this.args.controller.changeCompanyFilter(key, value); }

  get interestVisible() {
    return this.siteSettings.svdex_interest_enabled &&
      (this.siteSettings.svdex_interest_public_totals || (this.currentUser?.staff && this.siteSettings.svdex_interest_staff_preview));
  }

  get fields() {
    const controller = this.args.controller;
    const fields = controller.isFund
      ? [
        { key: "svdex_aum", label: "AUM", choices: MONEY_RANGES },
        { key: "svdex_location", label: "Location", choices: controller.locations, dropdown: true, filterable: true },
      ]
      : [
        { key: "svdex_valuation", label: "Last valuation", choices: MONEY_RANGES },
        { key: "svdex_type", label: "Entity type", choices: ENTITY_TYPES },
        { key: "svdex_funding", label: "Total funding", choices: MONEY_RANGES, dropdown: true },
      ];
    if (!controller.isFund && !this.stageFirst) fields.push({ key: "svdex_stage", label: "Stage", choices: controller.stages });
    if (controller.isFund && controller.kind !== "funds") {
      fields.unshift({ key: "svdex_type", label: "Entity type", choices: ENTITY_TYPES });
    }
    if (this.interestVisible) {
      fields.push({ key: "svdex_buy_interest", label: "Buy interest", choices: MONEY_RANGES, dropdown: true });
      if (controller.screener && !controller.isFund) fields.push({ key: "svdex_sell_interest", label: "Sell interest", choices: MONEY_RANGES, dropdown: true });
    }
    return fields;
  }

  <template>
    {{#if this.values.svdex_manager}}
      <FilterGroup @label="Fund manager">
        <DButton class="btn-flat" @translatedLabel="Show all managers" @icon="xmark" @action={{fn this.change "svdex_manager" null}} />
      </FilterGroup>
    {{/if}}
    {{#if this.stageFirst}}
      <FilterFacet @label="Stage" @choices={{@controller.stages}} @value={{this.values.svdex_stage}}
        @onChange={{fn this.change "svdex_stage"}} @filterable={{true}} />
    {{/if}}
    {{#if @controller.isFund}}
      <FilterFacet @label="Strategy" @choices={{@controller.strategies}} @value={{this.values.svdex_strategy}}
        @onChange={{fn this.change "svdex_strategy"}} @dropdown={{true}} @filterable={{true}} />
    {{else}}
      <FilterFacet @label="Sector" @choices={{@controller.sectors}} @value={{this.values.svdex_sector}}
        @onChange={{fn this.change "svdex_sector"}} @dropdown={{true}} @filterable={{true}} />
    {{/if}}
    <FilterFacet @label="Open offerings" @choices={{OPEN_OFFERING_OPTIONS}} @value={{this.values.svdex_open}}
      @onChange={{fn this.change "svdex_open"}} />
    <CompanySort @kind={{if @controller.isFund "funds" @controller.kind}} @order={{@controller.order}} @asc={{@controller.asc}}
      @onChange={{@controller.updateOrderAndAsc}} @screener={{@controller.screener}} />
    {{#each this.fields as |field|}}
      <FilterFacet @label={{field.label}} @choices={{field.choices}} @value={{get this.values field.key}}
        @onChange={{fn this.change field.key}} @dropdown={{field.dropdown}} @filterable={{or field.filterable (not field.dropdown)}} />
    {{/each}}
  </template>
}
