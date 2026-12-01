import Component from "@glimmer/component";
import { service } from "@ember/service";
import EventLocationFilter from "./svdex-event-location-filter.gjs";
import { isEventsCategory } from "../lib/svdex-feed-views";
import { isCategoryListPath, isOfferingCategory } from "../lib/svdex-offering-categories";
import { interestSide, isInterestCategory } from "../lib/svdex-interest-topics";
import DealFilters from "./svdex-deal-filters.gjs";
import DealFeedSort from "./svdex-deal-feed-sort.gjs";
import FilterGroup from "./svdex-filter-group.gjs";
import EventViewToggle from "./svdex-event-view-toggle.gjs";
import SidebarActionTarget from "./svdex-sidebar-action-target.gjs";
import DirectoryInterestAction from "./svdex-directory-interest-action.gjs";
import OfferingWorkspaceNav from "./svdex-offering-workspace-nav.gjs";

export default class CatalogSidebar extends Component {
  @service router;
  @service sidebarState;
  @service site;
  @service siteSettings;

  get visible() { return this.site.desktopView && this.sidebarState.showMainPanel; }
  get onSecurityDetail() { return this.visible && this.router.currentRouteName === "securities-interest"; }
  get security() { return this.onSecurityDetail && this.router.currentRoute.attributes; }
  get company() { return this.visible && ["independent-company", "independent-fund"].includes(this.router.currentRouteName) && this.router.currentRoute.attributes; }
  get onCalendar() { return this.router.currentRouteName?.startsWith("discourse-post-event-upcoming-events"); }

  get model() {
    if (this.onCalendar) {
      const category = this.site.categories.find(category => isEventsCategory(category, this.siteSettings));
      return category && { category };
    }
    const path = this.router.currentURL?.split("?")[0] || "";
    const category = this.site.categories.find(category => isCategoryListPath(category, path) && (
      isOfferingCategory(category.id, this.siteSettings, this.site) ||
      isEventsCategory(category, this.siteSettings) ||
      isInterestCategory(category)
    ));
    if (!category) return;
    const model = this.router.currentRoute?.attributes;
    return model?.category?.id === category.id ? model : { category };
  }

  get isDeal() { return isOfferingCategory(this.model?.category.id, this.siteSettings, this.site); }
  get isEvent() { return isEventsCategory(this.model?.category, this.siteSettings); }
  get isInterest() { return isInterestCategory(this.model?.category); }
  get filterLabel() {
    if (this.isDeal) return "Listing filters";
    if (this.isEvent) return "Event filters";
    const side = interestSide(this.router.currentRoute?.queryParams);
    return side === "buy" ? "Buying filters" : side === "sell" ? "Selling filters" : "Buying & Selling filters";
  }

  <template>
    {{#if this.security.offering}}
      <OfferingWorkspaceNav @offering={{this.security}} @sidebar={{true}} />
    {{else if this.company}}
      <OfferingWorkspaceNav @company={{this.company}} @sidebar={{true}} />
    {{/if}}
    {{#if (and this.visible this.model)}}
      <SidebarActionTarget @kind="create" />
    {{/if}}
    {{#let this.model as |model|}}
      {{#if (and this.visible model)}}
        <section class="sidebar-section svdex-page-filter-sidebar {{if this.isEvent 'svdex-event-filter-sidebar'}}"
          aria-label={{this.filterLabel}}>
          {{#unless this.onCalendar}}
            <FilterGroup @label="Search">
              <SidebarActionTarget @kind="search" />
            </FilterGroup>
          {{/unless}}
          {{#if (or this.isDeal this.isInterest)}}
            {{#if this.isDeal}}
              <DirectoryInterestAction @inSidebar={{true}} @heading="Indicate interest" />
            {{/if}}
            <DealFeedSort @offerings={{this.isDeal}} />
            {{#if this.isDeal}}<DealFilters @context={{model}} />{{/if}}
          {{else}}
            <div class="svdex-filter-groups">
              {{#if this.isEvent}}
                {{#if this.siteSettings.discourse_post_event_enabled}}
                  <FilterGroup @label="View"><EventViewToggle @category={{model.category}} @sidebar={{true}} /></FilterGroup>
                {{/if}}
              {{/if}}
              {{#if (and this.isEvent this.siteSettings.discourse_post_event_enabled (not this.onCalendar))}}
                <EventLocationFilter />
              {{/if}}
            </div>
          {{/if}}
        </section>
      {{/if}}
    {{/let}}
  </template>
}
