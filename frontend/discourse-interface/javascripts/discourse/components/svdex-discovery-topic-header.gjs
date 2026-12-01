import Component from "@glimmer/component";
import { service } from "@ember/service";
import { eq } from "truth-helpers";
import SortableColumn from "discourse/components/topic-list/header/sortable-column";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import { isInterestCategory } from "../lib/svdex-interest-topics";
import { isEventsCategory } from "../lib/svdex-feed-views";

export default class DiscoveryTopicHeader extends Component {
  @service site;
  @service siteSettings;
  get deals() { return isOfferingCategory(this.args.category?.id, this.siteSettings, this.site) || isInterestCategory(this.args.category); }
  get event() { return isEventsCategory(this.args.category, this.siteSettings); }
  get headingName() {
    if (this.deals) return "svdex-deal-title";
    if (this.event) return "svdex-event-title";
    return this.args.name;
  }
  get label() {
    if (this.deals) return "Listing";
    return this.event ? "Event" : "Post";
  }
  <template>
    <SortableColumn
      class={{if this.deals "svdex-deal-title-header" (if this.event "svdex-event-title-header")}}
      @activeOrder={{@activeOrder}}
      @ascending={{@ascending}}
      @bulkSelectEnabled={{@bulkSelectEnabled}}
      @bulkSelectHelper={{@bulkSelectHelper}}
      @canBulkSelect={{@canBulkSelect}}
      @canDoBulkActions={{@canDoBulkActions}}
      @category={{@category}}
      @changeSort={{@changeSort}}
      @forceName={{this.label}}
      @name={{this.headingName}}
      @order="default"
      @showBulkToggle={{@showBulkToggle}}
    />
  </template>
}

export const DealTermsHeading = <template>
  {{#unless @outletArgs.bulkSelectEnabled}}
    {{#if (eq @outletArgs.name "svdex-deal-title")}}
      <span class="svdex-catalog-details-heading">Terms</span>
    {{else if (eq @outletArgs.name "svdex-event-title")}}
      <span class="svdex-event-agenda-headings">
        <span>Event</span><span class="svdex-event-going-heading">Going</span>
      </span>
    {{/if}}
  {{/unless}}
</template>;
