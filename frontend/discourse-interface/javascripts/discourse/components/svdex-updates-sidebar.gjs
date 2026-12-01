import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { hash } from "@ember/helper";
import TagChooser from "discourse/select-kit/components/tag-chooser";
import { isUpdatesFeed } from "../lib/svdex-feed-views";
import DiscoverySearch from "./svdex-discovery-search.gjs";
import FilterGroup from "./svdex-filter-group.gjs";

export default class LatestSidebar extends Component {
  @service router;
  @service sidebarState;
  @service site;
  @service siteSettings;

  get visible() {
    return this.site.desktopView && this.sidebarState.showMainPanel &&
      isUpdatesFeed({ routeName: this.router.currentRouteName, query: this.router.currentRoute?.queryParams });
  }

  get tags() {
    const value = this.router.currentRoute?.queryParams?.tags;
    return Array.isArray(value) ? value : (value || "").split(/\s+/).filter(Boolean);
  }

  @action changeTags(items = []) {
    const url = new URL(this.router.currentURL, window.location.origin);
    const tags = items.map(item => item.name || item);
    url.searchParams.delete("page");
    if (!url.searchParams.has("svdex_topics")) url.searchParams.set("svdex_topics", "1");
    if (tags.length) url.searchParams.set("tags", tags.join(" "));
    else url.searchParams.delete("tags");
    this.router.transitionTo(`${url.pathname}${url.search}`);
  }

  <template>
    {{#if this.visible}}
      <section class="sidebar-section svdex-page-filter-sidebar svdex-updates-filter-sidebar" aria-label="Latest filters">
        <FilterGroup @label="Search">
          <div class="svdex-sidebar-search">
            <DiscoverySearch @sidebar={{true}} @placeholder="Search posts" />
          </div>
        </FilterGroup>
        {{#if this.siteSettings.tagging_enabled}}
          <FilterGroup @label="Tags">
            <TagChooser @tags={{this.tags}} @onChange={{this.changeTags}} @allowCreate={{false}}
              @everyTag={{true}} @unlimitedTagCount={{true}}
              @options={{hash translatedNone="Choose tags" headerAriaLabel="Tags" closeOnChange=true}} />
          </FilterGroup>
        {{/if}}
      </section>
    {{/if}}
  </template>
}
