import Component from "@glimmer/component";
import { service } from "@ember/service";
import LatestTopicListItem from "discourse/components/topic-list/latest-topic-list-item";
import TopicExcerpt from "discourse/components/topic-list/topic-excerpt";
import { isCategoryListPath, isOfferingCategory } from "../lib/svdex-offering-categories";
import { interestSide, isInterestCategory } from "../lib/svdex-interest-topics";
import { interestTerms, listingTitleDetails, offeringTerms } from "../lib/svdex-offering-terms";
import { OfferingTermDetails } from "./svdex-home-offer-details.gjs";

export function isCatalogCategory(category, settings, site) {
  return isOfferingCategory(category?.id, settings, site);
}

export default <template>
  <td class="topic-list-data svdex-catalog-overview-cell">
    <LatestTopicListItem @topic={{@topic}} />
  </td>
</template>;

class CatalogOverviewOutlet extends Component {
  @service router;
  @service site;
  @service siteSettings;

  get topic() { return this.args.outletArgs.topic; }

  get category() {
    if (this.site.mobileView) return;
    const path = this.router.currentURL.split("?")[0];
    return this.site.categories.find(category =>
      (isCatalogCategory(category, this.siteSettings, this.site) ||
        (isInterestCategory(category) && interestSide(this.router.currentRoute?.queryParams))) &&
      isCategoryListPath(category, path)
    );
  }

  get active() { return Boolean(this.category); }
  get interest() { return isInterestCategory(this.category); }
  get securities() { return this.interest || isOfferingCategory(this.category?.id, this.siteSettings, this.site); }
  get statedInterest() { return interestTerms(this.topic.excerpt); }
}

export class CatalogTitleDetails extends CatalogOverviewOutlet {
  get details() { return this.securities && listingTitleDetails(this.topic, this.siteSettings, this.site); }

  <template>
    {{#if this.details}}<span class="svdex-listing-title-details"> · {{this.details}}</span>{{/if}}
  </template>
}

export class CatalogOverviewLogo extends CatalogOverviewOutlet {
  <template>
    {{#if this.topic.svdex_organization_logo}}
      <div class="topic-poster">
        <img class="avatar svdex-topic-logo" src={{this.topic.svdex_organization_logo}}
          width="48" height="48" alt="" loading="lazy" />
      </div>
    {{else}}
      {{yield}}
    {{/if}}
  </template>
}

export class CatalogOverviewPreview extends CatalogOverviewOutlet {
  get summary() {
    return this.topic.svdex_listing?.summary;
  }
  get showExcerpt() {
    return this.topic.hasExcerpt && (!this.interest || this.statedInterest.missing);
  }

  <template>
    {{#unless this.active}}{{yield}}{{/unless}}
    {{#unless this.topic.isPrivateMessage}}
      {{#if this.summary}}
        <a class="topic-excerpt svdex-catalog-overview-preview" href={{this.topic.url}}>
          <span title={{this.summary}}>{{this.summary}}</span>
        </a>
      {{else if this.showExcerpt}}
        <div class="svdex-compact-excerpt"><TopicExcerpt @topic={{this.topic}} /></div>
      {{/if}}
    {{/unless}}
  </template>
}

export class CatalogOverviewTerms extends CatalogOverviewOutlet {
  get terms() {
    const topic = this.topic;
    if (topic.svdex_listing) return offeringTerms(topic.svdex_listing, topic.title);
    return this.statedInterest;
  }

  get showProgress() { return this.terms.progress !== null; }

  <template>
    {{#if this.securities}}
      <OfferingTermDetails
        class="svdex-catalog-row-terms"
        @terms={{this.terms}}
        @showProgress={{this.showProgress}}
      />
    {{/if}}
    {{yield}}
  </template>
}
