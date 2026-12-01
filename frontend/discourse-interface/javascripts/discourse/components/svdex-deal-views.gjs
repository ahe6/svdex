import Component from "@glimmer/component";
import { service } from "@ember/service";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import SecuritiesTabs from "./svdex-securities-tabs.gjs";

export default class DealViews extends Component {
  @service router;
  @service site;
  @service siteSettings;

  get category() { return this.args.outletArgs.category; }
  get offerings() {
    const query = this.router.currentRoute?.queryParams;
    return isOfferingCategory(this.category?.id, this.siteSettings, this.site) && query?.svdex_deal_type !== "secondary";
  }
  get visible() {
    return this.router.currentRoute?.queryParams.svdex_view !== "directory" &&
      isOfferingCategory(this.category?.id, this.siteSettings, this.site);
  }

  <template>
    {{#if this.visible}}<SecuritiesTabs @offerings={{this.offerings}} />{{/if}}
  </template>
}
