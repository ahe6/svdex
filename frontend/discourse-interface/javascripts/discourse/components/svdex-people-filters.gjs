import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { fn } from "@ember/helper";
import { MONEY_RANGES } from "../lib/svdex-company-filters";
import { AGE_RANGES } from "../lib/svdex-people-filters";
import FilterFacet from "./svdex-filter-facet.gjs";
import CompanySort from "./svdex-company-sort.gjs";
import FilterTrigger from "./svdex-filter-trigger.gjs";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";

const Fields = <template>
  <CompanySort @options={{@sorts}} @defaultOrder="username" @order={{@controller.order}} @asc={{@ascending}}
    @onChange={{@controller.updateOrderAndAsc}} />
  <FilterFacet @label="Role" @choices={{@controller.roles}} @value={{@controller.svdex_role}}
    @onChange={{fn @controller.changeFilter "svdex_role"}} @dropdown={{true}} @filterable={{true}} />
  <FilterFacet @label="Age" @choices={{AGE_RANGES}} @value={{@controller.svdex_age_range}}
    @onChange={{fn @controller.changeFilter "svdex_age_range"}} />
  <FilterFacet @label="Location" @choices={{@controller.locations}} @value={{@controller.svdex_location}}
    @onChange={{fn @controller.changeFilter "svdex_location"}} @dropdown={{true}} @filterable={{true}} />
  <FilterFacet @label="All-Time Money" @choices={{MONEY_RANGES}} @value={{@controller.svdex_money_range}}
    @onChange={{fn @controller.changeFilter "svdex_money_range"}} />
</template>;

export default class PeopleFilters extends Component {
  @tracked open = false;
  sorts = [
    { id: "username:asc", name: "Name: A–Z", field: "username", asc: true },
    { id: "username:desc", name: "Name: Z–A", field: "username", asc: null },
    { id: "svdex_age:desc", name: "Age: oldest first", field: "svdex_age", asc: null },
    { id: "svdex_age:asc", name: "Age: youngest first", field: "svdex_age", asc: true },
    { id: "svdex_net_worth:desc", name: "All-Time Money: highest first", field: "svdex_net_worth", asc: null },
    { id: "svdex_net_worth:asc", name: "All-Time Money: lowest first", field: "svdex_net_worth", asc: true },
  ];
  get ascending() {
    const controller = this.args.controller;
    return controller.params ? controller.params.asc : controller.asc;
  }
  @action show(event) { this.trigger = event?.currentTarget; this.open = true; }
  @action close() { this.open = false; this.trigger?.focus(); }
  <template>
    {{#if @inline}}
      <Fields @controller={{@controller}} @sorts={{this.sorts}} @ascending={{this.ascending}} />
    {{else}}
      <span class="svdex-people-filter-control">
        <FilterTrigger @active={{@controller.hasPeopleFilters}} @action={{this.show}} />
      </span>
      {{#if this.open}}
        <DModal @title="Filters" @closeModal={{this.close}} class="svdex-company-filters-modal">
          <:body>
            <div class="svdex-filter-groups">
              <Fields @controller={{@controller}} @sorts={{this.sorts}} @ascending={{this.ascending}} />
            </div>
          </:body>
          <:footer>
            <DButton @translatedLabel="Done" @action={{this.close}} class="btn-primary" />
          </:footer>
        </DModal>
      {{/if}}
    {{/if}}
  </template>
}
