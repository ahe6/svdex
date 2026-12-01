import DealFeedSort from "./svdex-deal-feed-sort.gjs";
import EventLocationFilter from "./svdex-event-location-filter.gjs";
import { isEventsCategory } from "../lib/svdex-feed-views";
import { isInterestCategory } from "../lib/svdex-interest-topics";
import Component from "@glimmer/component";
import { service } from "@ember/service";
import { registerDestructor } from "@ember/destroyable";
import DModal from "discourse/ui-kit/d-modal";
import DButton from "discourse/ui-kit/d-button";
import BreadCrumbs from "discourse/components/bread-crumbs";

// Use the same selectors as core breadcrumbs, inside the mobile filter panel.
export default class CategoryFiltersModal extends Component {
  @service site;
  @service siteSettings;
  @service router;

  constructor() {
    super(...arguments);
    const close = () => this.args.closeModal();
    this.router.on("routeDidChange", close);
    registerDestructor(this, () => this.router.off("routeDidChange", close));
  }

  get categories() {
    return this.site.categoriesList.filter(category =>
      (this.siteSettings.allow_uncategorized_topics || category.id !== this.site.uncategorized_category_id)
    );
  }


  get events() { return isEventsCategory(this.args.model.category, this.siteSettings); }
  get interest() { return isInterestCategory(this.args.model.category); }

  <template>
    <DModal @title="Filters" @closeModal={{@closeModal}} class="svdex-listing-filters-modal">
      <:body>
        {{#if this.events}}
          <EventLocationFilter />
        {{else if this.interest}}
          <DealFeedSort />
        {{else}}
          <BreadCrumbs class="svdex-mobile-native-filters" @categories={{this.categories}}
            @category={{@model.category}} @tag={{@model.tag}} @additionalTags={{@model.additionalTags}} />
        {{/if}}
      </:body>
      <:footer>
        <DButton @translatedLabel="Done" @action={{@closeModal}} class="btn-primary" />
      </:footer>
    </DModal>
  </template>
}
