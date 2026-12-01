import Component from "@glimmer/component";
import { service } from "@ember/service";
import { dealFilterLabels, dealFilters } from "../lib/svdex-deal-filters";
import { isOfferingCategory } from "../lib/svdex-offering-categories";

export default class DealFilterSummary extends Component {
  @service router;
  @service site;
  @service siteSettings;

  get labels() {
    const { category, tag } = this.args.outletArgs;
    if (!isOfferingCategory(category?.id, this.siteSettings, this.site)) return [];
    const additionalTags = this.router.currentRoute?.attributes?.additionalTags;
    return dealFilterLabels(dealFilters(this.router.currentURL || "", { tag, additionalTags }));
  }

  <template>
    {{#if this.labels.length}}
      <section class="svdex-deal-filter-summary" aria-label="Applied listing filters">
        <strong>Filtered by</strong>
        <ul>
          {{#each this.labels as |label|}}<li>{{label}}</li>{{/each}}
        </ul>
      </section>
    {{/if}}
  </template>
}
