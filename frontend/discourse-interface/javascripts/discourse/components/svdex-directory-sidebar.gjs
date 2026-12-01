import Component from "@glimmer/component";
import { getOwner } from "@ember/owner";
import { service } from "@ember/service";
import CompanyFilterFields from "./svdex-company-filter-fields.gjs";
import DirectoryInterestAction from "./svdex-directory-interest-action.gjs";
import FilterGroup from "./svdex-filter-group.gjs";
import PeopleFilters from "./svdex-people-filters.gjs";
import SidebarActionTarget from "./svdex-sidebar-action-target.gjs";

const directoryRoutes = new Set(["companies", "funds", "people", "independent-companies", "independent-funds", "independent-people"]);

export default class DirectorySidebar extends Component {
  @service router;
  @service sidebarState;
  @service site;

  get controller() {
    const route = this.router.currentRouteName;
    if (this.site.desktopView && this.sidebarState.showMainPanel && directoryRoutes.has(route)) {
      return getOwner(this).lookup(`controller:${route}`);
    }
  }

  get people() { return ["people", "independent-people"].includes(this.router.currentRouteName); }
  get label() { return this.people ? "People filters" : this.controller?.isFund ? "Fund filters" : "Company filters"; }
  get companyScreener() { return this.controller?.screener && !this.people && !this.controller.isFund; }

  <template>
    {{#let this.controller as |controller|}}
      {{#if controller}}
        <SidebarActionTarget @kind="create" />
        <section class="sidebar-section svdex-page-filter-sidebar svdex-directory-filter-sidebar" aria-label={{this.label}}>
          <FilterGroup @label="Search">
            <SidebarActionTarget @kind="search" />
          </FilterGroup>
          {{#if this.companyScreener}}
            <DirectoryInterestAction @controller={{controller}} @inSidebar={{true}} @heading="Indicate interest" />
          {{/if}}
          <div class="svdex-filter-groups">
            {{#if this.people}}
              <PeopleFilters @controller={{controller}} @inline={{true}} />
            {{else}}
              <CompanyFilterFields @controller={{controller}} />
            {{/if}}
          </div>
        </section>
      {{/if}}
    {{/let}}
  </template>
}
