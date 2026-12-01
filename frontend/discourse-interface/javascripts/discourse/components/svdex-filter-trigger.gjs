import Component from "@glimmer/component";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";

export default class FilterTrigger extends Component {
  @service site;
  get title() {
    if (!this.args.active) return "Filters";
    return this.args.count ? `Filters (${this.args.count} active)` : "Filters (active)";
  }
  <template>
    <DButton
      @icon={{if this.site.mobileView "filter" "angle-down"}}
      @translatedLabel={{unless this.site.mobileView "Filter"}}
      @translatedTitle={{this.title}}
      @translatedAriaLabel={{this.title}}
      @action={{@action}}
      class="btn-default svdex-filter-trigger {{if @active 'has-active-filters'}}"
    />
  </template>
}
