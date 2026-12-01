import Component from "@glimmer/component";
import { service } from "@ember/service";
import TopicExcerpt from "discourse/components/topic-list/topic-excerpt";
import { isEventsCategory } from "../lib/svdex-feed-views";
import { isCategoryListPath } from "../lib/svdex-offering-categories";
import { EventDescription } from "./svdex-event-list-columns.gjs";

export default class ListingHomePreview extends Component {
  @service router;
  @service siteSettings;

  get topic() { return this.args.outletArgs.topic; }
  get event() {
    const category = this.topic.category;
    return isEventsCategory(category, this.siteSettings) && isCategoryListPath(category, this.router.currentURL.split("?")[0]);
  }
  get data() { return this.topic.svdex_listing; }
  get summary() { return this.data?.summary?.trim(); }
  get visible() { return !this.topic.isPrivateMessage && !(this.args.outletArgs.expandPinned && this.topic.hasExcerpt); }

  <template>
    {{#if this.event}}
      <EventDescription @topic={{this.topic}} />
    {{else if this.visible}}
      {{#if this.summary}}
        <a class="topic-excerpt svdex-home-listing-preview" href={{this.topic.url}}>
          <span class="svdex-home-listing-summary" title={{this.summary}}>{{this.summary}}</span>
        </a>
      {{else}}
        <TopicExcerpt @topic={{this.topic}} />
      {{/if}}
    {{/if}}
  </template>
}
