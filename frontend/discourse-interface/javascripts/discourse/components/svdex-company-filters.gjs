import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import FilterTrigger from "./svdex-filter-trigger.gjs";
import CompanyFiltersModal from "./svdex-company-filters-modal.gjs";

export default class CompanyFilters extends Component {
  @tracked filtersOpen = false;
  @action filters(event) { this.filterTrigger = event?.currentTarget; this.filtersOpen = true; }
  @action closeFilters() { this.filtersOpen = false; this.filterTrigger?.focus(); }
  <template>
      <FilterTrigger @active={{@controller.hasCompanyFilters}} @action={{this.filters}} />
      {{#if this.filtersOpen}}
        <CompanyFiltersModal @model={{@controller}} @closeModal={{this.closeFilters}} />
      {{/if}}
  </template>
}
