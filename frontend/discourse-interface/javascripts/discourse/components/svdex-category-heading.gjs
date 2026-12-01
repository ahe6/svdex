import Component from "@glimmer/component";
import { service } from "@ember/service";
import bodyClass from "discourse/helpers/body-class";
import { isUntabbedCategory } from "../lib/svdex-feed-views";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import { interestSide, isInterestCategory } from "../lib/svdex-interest-topics";
import ListingQuickFilters from "./svdex-listing-quick-filters.gjs";

export default class CategoryHeading extends Component {
  @service site;
  @service siteSettings;
  @service router;

  get category() { return this.args.outletArgs.category; }
  get offering() { return isOfferingCategory(this.category?.id, this.siteSettings, this.site); }
  get interest() { return isInterestCategory(this.category); }
  get interestSide() { return interestSide(this.router.currentRoute?.queryParams); }
  get quickFilters() { return isUntabbedCategory(this.category, this.siteSettings, this.site); }

  get showMobileEventsLabel() {
    return this.site.mobileView && !this.offering && !this.siteSettings.discourse_post_event_enabled &&
      !this.router.currentRouteName?.startsWith("discourse-post-event-upcoming-events");
  }

  get label() {
    if (this.category) return this.category.name;
    if (this.args.outletArgs.tag) return this.args.outletArgs.tag.name;
  }

  <template>
    {{#if this.interest}}
      {{#if this.interestSide}}{{bodyClass "svdex-interest-feed"}}{{/if}}
      <div class="svdex-catalog-heading"><h2>{{this.category.name}}</h2></div>
    {{else if this.quickFilters}}
      {{#if this.showMobileEventsLabel}}
        <span class="svdex-mobile-list-label list-control-toggle-link-trigger" aria-hidden="true">Events</span>
      {{/if}}
      {{#unless this.offering}}<ListingQuickFilters />{{/unless}}
    {{else if this.site.mobileView}}
      {{#if this.label}}<div class="svdex-mobile-heading-row"><h2 class="svdex-mobile-category-heading">{{this.label}}</h2></div>{{/if}}
    {{/if}}
  </template>
}
