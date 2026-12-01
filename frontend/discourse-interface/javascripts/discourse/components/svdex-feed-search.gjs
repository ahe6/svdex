import Component from "@glimmer/component";
import { action } from "@ember/object";
import { hash } from "@ember/helper";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DiscoverySearch from "./svdex-discovery-search.gjs";
import OfferingSearch from "./svdex-offering-search.gjs";
import SidebarAction from "./svdex-sidebar-action.gjs";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import { isInterestCategory } from "../lib/svdex-interest-topics";
import { isCommunityCategory, isEventsCategory, isUpdatesFeed } from "../lib/svdex-feed-views";

const FeedSearchModal = <template>
  <DModal @title="Search" @closeModal={{@closeModal}} class="svdex-feed-search-modal">
    <:body>
      {{#if @model.offering}}
        <ul class="svdex-mobile-filter-fields">
          <OfferingSearch @panel={{true}} @onSearch={{@closeModal}}
            @outletArgs={{hash currentCategory=@model.outletArgs.category tag=@model.outletArgs.tag}} />
        </ul>
      {{else}}
        <DiscoverySearch @panel={{true}} @outletArgs={{@model.outletArgs}} @onSearch={{@closeModal}} />
      {{/if}}
    </:body>
  </DModal>
</template>;

export default class FeedSearch extends Component {
  @service modal;
  @service router;
  @service site;
  @service siteSettings;

  get offering() {
    return isOfferingCategory(this.args.outletArgs.category?.id, this.siteSettings, this.site);
  }

  get visible() {
    const category = this.args.outletArgs.category;
    if (this.site.mobileView && isEventsCategory(category, this.siteSettings)) return false;
    if (isCommunityCategory(category) && !isInterestCategory(category)) return false;
    const route = this.router.currentRouteName || "";
    if (isUpdatesFeed({ routeName: route, query: this.router.currentRoute?.queryParams })) return this.site.mobileView;
    return !/overview|forums|categories/.test(route) &&
      (/^discovery\./.test(route) || (this.args.outletArgs.category && /^tags\./.test(route)));
  }

  get active() {
    const query = this.router.currentRoute?.queryParams;
    return Boolean(this.offering ? query?.svdex_company : query?.search);
  }

  @action open() {
    this.modal.show(FeedSearchModal, { model: { offering: this.offering, outletArgs: this.args.outletArgs } });
  }

  <template>
    {{#if this.visible}}
      <SidebarAction @kind="search">
        {{#if this.offering}}
          {{#unless this.site.mobileView}}
            <ul class="svdex-offering-toolbar-search">
              <OfferingSearch @outletArgs={{hash currentCategory=@outletArgs.category tag=@outletArgs.tag}} />
            </ul>
          {{/unless}}
        {{else}}
          <DiscoverySearch @outletArgs={{@outletArgs}} />
        {{/if}}
        <DButton class="btn-default svdex-search-trigger svdex-feed-search-trigger {{if this.active 'has-active-search'}}"
          @icon="magnifying-glass" @translatedTitle="Search this page" @translatedAriaLabel="Search this page" @action={{this.open}} />
      </SidebarAction>
    {{/if}}
  </template>
}
