import Component from "@glimmer/component";
import { service } from "@ember/service";
import BulkSelectCheckbox from "discourse/components/topic-list/bulk-select-checkbox";
import PostCountOrBadges from "discourse/components/topic-list/post-count-or-badges";
import TopicLink from "discourse/components/topic-list/topic-link";
import TopicStatus from "discourse/components/topic-status";
import TopicExcerpt from "discourse/components/topic-list/topic-excerpt";
import DUserLink from "discourse/ui-kit/d-user-link";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dCategoryLink from "discourse/ui-kit/helpers/d-category-link";
import dDiscourseTags from "discourse/ui-kit/helpers/d-discourse-tags";
import dFormatDate from "discourse/ui-kit/helpers/d-format-date";
import { isCategoryListPath, isOfferingCategory } from "../lib/svdex-offering-categories";
import { interestSide, isInterestCategory } from "../lib/svdex-interest-topics";
import { isEventsCategory, isUpdatesFeed } from "../lib/svdex-feed-views";
import { interestTerms, listingTitleDetails, termsText, topicTermsPreview } from "../lib/svdex-offering-terms";
import { EventAgendaRow } from "./svdex-event-list-columns.gjs";

// Keep the same compact offering preview in dedicated lists and mixed feeds.
// Core still renders desktop and ordinary topics.
export default class OfferingMobileCard extends Component {
  @service site;
  @service siteSettings;
  @service router;
  get topic() { return this.args.outletArgs.topic; }
  get data() { return this.topic.svdex_listing; }
  get visible() {
    return this.site.mobileView && (this.data || this.interest || this.event) &&
      !isUpdatesFeed({ routeName: this.router.currentRouteName, query: this.router.currentRoute?.queryParams });
  }
  get category() {
    const path = this.router.currentURL.split("?")[0];
    return this.site.categories.find(category => isCategoryListPath(category, path));
  }
  get event() { return isEventsCategory(this.category, this.siteSettings); }
  get interest() { return isInterestCategory(this.category) && interestSide(this.router.currentRoute?.queryParams); }
  get securities() { return this.interest || isOfferingCategory(this.category?.id, this.siteSettings, this.site); }
  get titleDetails() { return this.securities && listingTitleDetails(this.topic, this.siteSettings, this.site); }
  get statedInterest() { return interestTerms(this.topic.excerpt); }
  get termsText() {
    if (this.interest && !this.topic.svdex_listing) return termsText(this.statedInterest);
    if (this.securities) return topicTermsPreview(this.topic);
  }
  get summary() { return this.data?.summary; }
  get showExcerpt() { return this.interest && this.statedInterest.missing && this.topic.hasExcerpt; }
  <template>
    {{#if (and this.visible this.event)}}
      <EventAgendaRow @topic={{this.topic}} @outletArgs={{@outletArgs}} />
    {{else if this.visible}}
      <td class="topic-list-data svdex-offering-mobile-cell">
        <article class="svdex-offering-card">
          <div class="user-info small svdex-offering-card__identity">
            {{#if @outletArgs.bulkSelectEnabled}}
              <BulkSelectCheckbox @isSelected={{@outletArgs.isSelected}} @onToggle={{@outletArgs.onBulkSelectToggle}} @topic={{this.topic}} />
            {{else}}
              {{#if this.topic.svdex_organization_logo}}
                <div class="user-image">
                  <div class="user-image-inner">
                    <img class="avatar svdex-topic-logo" src={{this.topic.svdex_organization_logo}} width="48" height="48" alt="" loading="lazy" />
                  </div>
                </div>
              {{else if this.interest}}
                <div class="user-image"><DUserLink @user={{this.topic.lastPosterUser}}>{{dAvatar this.topic.lastPosterUser imageSize="large"}}</DUserLink></div>
              {{/if}}
            {{/if}}
            <div class="user-detail">
              <div class="name-line">
                <span class="name-wrapper">
                  <TopicStatus @context="topic-list" @topic={{this.topic}} />
                  <TopicLink class="name raw-link raw-topic-link" @topic={{this.topic}} />
                  {{#if this.titleDetails}}<span class="svdex-listing-title-details"> · {{this.titleDetails}}</span>{{/if}}
                  {{#if this.topic.unseen}}<span class="badge-notification new-topic"></span>{{/if}}
                </span>
                {{#if this.summary}}
                  <a href={{this.topic.url}} class="svdex-offering-card__summary">{{this.summary}}</a>
                {{else if this.showExcerpt}}
                  <div class="svdex-compact-excerpt"><TopicExcerpt @topic={{this.topic}} /></div>
                {{/if}}
              </div>
            </div>
            <span class="svdex-offering-card__replies"><PostCountOrBadges @postBadgesEnabled={{@outletArgs.showTopicPostBadges}} @topic={{this.topic}} /></span>
          </div>
          {{#if this.termsText}}
            <a href={{this.topic.url}} class="topic-excerpt svdex-offering-card__preview">
              {{#if this.securities}}<span class="svdex-mobile-terms-label">Terms</span>{{/if}}
              {{this.termsText}}
            </a>
          {{/if}}
          <div class="svdex-offering-card__footer">
            <span class="svdex-offering-card__tags topic-item-stats__category-tags">
              {{#unless this.securities}}
                {{#unless @outletArgs.hideCategory}}{{dCategoryLink this.topic.category}}{{/unless}}
                {{dDiscourseTags this.topic mode="list"}}
              {{/unless}}
            </span>
            <a class="age activity" title={{this.topic.bumpedAtTitle}} href={{this.topic.lastPostUrl}}>{{dFormatDate this.topic.bumpedAt format="tiny" noTitle="true"}}</a>
          </div>
        </article>
      </td>
    {{else}}
      {{yield}}
    {{/if}}
  </template>
}
