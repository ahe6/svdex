import Component from "@glimmer/component";
import { action } from "@ember/object";
import { hash } from "@ember/helper";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import DButton from "discourse/ui-kit/d-button";
import DLoadMore from "discourse/ui-kit/d-load-more";
import { interestCategory } from "../lib/svdex-interest-topics";
import { offeringsCategory } from "../lib/svdex-securities-urls";
import SecuritiesDirectory from "./svdex-securities-directory.gjs";
import DealListRow from "./svdex-deal-list-row.gjs";

const PREVIEW_LIMIT = 3;

const views = {
  bids: { heading: "Published bids", empty: "No published bids.", tag: "buy-interest" },
  asks: { heading: "Published asks", empty: "No published asks.", tag: "sell-interest" },
  offerings: { heading: "Your offerings", empty: "No offerings found." },
};

function topicSummary(topic) {
  if (topic.svdex_listing?.summary) return topic.svdex_listing.summary;
  if (!topic.excerpt) return;

  const excerpt = document.createElement("template");
  excerpt.innerHTML = topic.excerpt;
  return excerpt.content.textContent.trim();
}

export default class DealRecords extends Component {
  @service currentUser;
  @service site;
  @service siteSettings;
  @service store;
  @tracked state;

  get config() { return views[this.args.view]; }
  get rows() {
    const descriptionTopics = new Set(this.site.categories.map(category => Number(category.topic_url?.match(/\/(\d+)\/?$/)?.[1])));
    return (this.state?.list?.topics ?? []).filter(topic => !descriptionTopics.has(Number(topic.id)));
  }

  get visibleRows() {
    return this.args.full ? this.rows : this.rows.slice(0, PREVIEW_LIMIT);
  }

  get hasMore() { return Boolean(this.state?.list?.more_topics_url); }
  get showFullList() { return !this.args.full && (this.rows.length > PREVIEW_LIMIT || this.hasMore); }

  get offerings() { return this.args.view === "offerings"; }
  topicListQuery() {
    const { tag } = this.config;

    const parent = this.site.categories.find(category => Number(category.id) === Number(this.siteSettings.svdex_listings_category_id));
    const category = tag ? interestCategory(this.site) : parent ?? offeringsCategory(this.site, this.siteSettings);
    if (!category) return;

    const params = { order: "activity", category: category.id };
    if (tag) Object.assign(params, { tags: [tag], match_all_tags: true });
    if (this.args.view === "bids") params.no_subcategories = true;
    return {
      filter: `topics/created-by/${encodeURIComponent(this.currentUser.username_lower)}`,
      params,
    };
  }

  @action focusHeading(heading) {
    heading.focus({ preventScroll: true });
    window.scrollTo(0, 0);
  }

  @action async load() {
    const state = this.state;
    if (this.isDestroying || !this.currentUser || state?.loading || (state?.list && !this.hasMore)) return;

    const query = this.topicListQuery();
    if (!query) {
      this.state = {};
      return;
    }

    this.state = { list: state?.list, loading: true };
    try {
      let list = state?.list;
      if (list) {
        await list.loadMore();
      } else {
        list = await this.store.findFiltered("topicList", query);
      }
      if (!this.isDestroying) this.state = { list };
    } catch {
      if (!this.isDestroying) {
        state?.list?.set("loadingMore", false);
        this.state = { list: state?.list, failed: true };
      }
    }
  }

  <template>
    <section class="svdex-owned-listings" aria-label={{this.config.heading}} {{didInsert this.load}}>
      {{#if @full}}
        <h1 class="svdex-owned-list-title" tabindex="-1" {{didInsert this.focusHeading}}>{{@label}}</h1>
      {{else}}
        <h2 class="svdex-owned-section-title">{{@label}}</h2>
      {{/if}}
      <div>
        {{#if this.visibleRows.length}}
          {{#if this.offerings}}
            <SecuritiesDirectory @topics={{this.visibleRows}} @scoped={{true}} />
          {{else}}
            <ul class="svdex-owned-rows">
              {{#each this.visibleRows key="id" as |topic|}}
                <DealListRow @title={{topic.title}} @url={{topic.url}} @summary={{topicSummary topic}} @date={{topic.created_at}} />
              {{/each}}
            </ul>
          {{/if}}
        {{else if (and this.state (not (or this.state.loading this.state.failed)))}}
          <p class="svdex-section-empty">{{this.config.empty}}</p>
        {{/if}}
      </div>
      {{#if (and @full this.hasMore (not this.state.failed))}}
        <DLoadMore @action={{this.load}} @isLoading={{this.state.loading}} />
      {{/if}}
      {{#if this.state.loading}}<p role="status">Loading your listings…</p>{{/if}}
      {{#if this.state.failed}}<p role="alert">Your listings couldn’t be loaded.</p>{{/if}}
      {{#if (or this.showFullList this.state.failed)}}
        <div class="svdex-owned-actions">
          {{#if this.state.failed}}
            <DButton class="btn-default" @translatedLabel="Try again" @action={{this.load}} />
          {{else}}
            <LinkTo @route="my-listings" @query={{hash section=@view svdex_type=@scope}} class="svdex-owned-more">Show more</LinkTo>
          {{/if}}
        </div>
      {{/if}}
    </section>
  </template>
}
