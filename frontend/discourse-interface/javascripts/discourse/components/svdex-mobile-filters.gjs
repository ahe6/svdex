import { usesSectorFilter, isOverviewDirectory } from "../lib/svdex-sector-navigation";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import { isEventsCategory, isUntabbedCategory } from "../lib/svdex-feed-views";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { service } from "@ember/service";
import { action } from "@ember/object";
import CategoryFiltersModal from "./svdex-category-filters-modal.gjs";
import ListingFiltersModal from "./svdex-listing-filters-modal.gjs";
import { activeFilterCount } from "../lib/svdex-mobile-filters";
import { dealFilterCount, dealFilters } from "../lib/svdex-deal-filters";
import FilterTrigger from "./svdex-filter-trigger.gjs";

export default class ListingMobileFilters extends Component {
  @service modal;
  @service router;
  @service site;
  @service siteSettings;
  @tracked dealFiltersOpen = false;
  get isOffering() {
    return isOfferingCategory(this.args.outletArgs.category?.id, this.siteSettings, this.site);
  }
  get visible() {
    if (isOverviewDirectory(this.router.currentRouteName) || this.router.currentRouteName?.startsWith("chat")) return false;
    const args = this.args.outletArgs;
    if (this.router.currentRouteName?.startsWith("discourse-post-event-upcoming-events")) return false;
    if (isEventsCategory(args.category, this.siteSettings)) {
      return this.site.mobileView && this.siteSettings.discourse_post_event_enabled && !this.args.quickToolbar;
    }
    const quickToolbar = isUntabbedCategory(args.category, this.siteSettings, this.site);
    if (quickToolbar !== Boolean(this.args.quickToolbar)) return false;
    if (this.siteSettings.tagging_enabled && usesSectorFilter(args.category, this.router.currentRouteName)) return false;
    return Boolean(args.category || args.tag);
  }
  get count() {
    if (this.isOffering) return dealFilterCount(dealFilters(this.router.currentURL || "", this.args.outletArgs));
    const query = this.router.currentRoute?.queryParams;
    if (isEventsCategory(this.args.outletArgs.category, this.siteSettings)) {
      return Number(Boolean(query?.svdex_event_location));
    }
    return activeFilterCount(query, this.args.outletArgs.tag, this.args.outletArgs.additionalTags);
  }
  get active() { return this.count > 0; }
  get filterContext() { return this.args.outletArgs; }

  @action open(event) {
    if (this.isOffering) {
      this.trigger = event?.currentTarget;
      this.dealFiltersOpen = true;
    } else {
      this.modal.show(CategoryFiltersModal, { model: this.filterContext });
    }
  }

  @action closeDealFilters() {
    this.dealFiltersOpen = false;
    this.trigger?.focus();
  }

  <template>
    {{#if this.visible}}
      <span class="svdex-mobile-filters">
        <FilterTrigger @active={{this.active}} @count={{this.count}} @action={{this.open}} />
      </span>
      {{#if this.dealFiltersOpen}}
        <ListingFiltersModal @model={{this.filterContext}} @closeModal={{this.closeDealFilters}} />
      {{/if}}
    {{/if}}
  </template>
}
