import SecuritiesDirectory from "./svdex-securities-directory.gjs";
import RestrictedDealLink from "./svdex-restricted-deal-link.gjs";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import Component from "@glimmer/component";
import { service } from "@ember/service";
import DEmptyState from "discourse/ui-kit/d-empty-state";

export default class OfferingsEmptyState extends Component {
  @service site;
  @service siteSettings;
  @service router;
  get securitiesDirectory() {
    const { category, model } = this.args.outletArgs;
    return Boolean(model?.list) && isOfferingCategory(category?.id, this.siteSettings, this.site);
  }
  get feedPreview() {
    const { name, queryParams } = this.router.currentRoute || {};
    return name === "discovery.latest" && !queryParams?.search && !queryParams?.tags?.length &&
      !["feedback", "following"].includes(queryParams?.svdex_topics) &&
      this.args.outletArgs.model?.list?.topic_list?.svdex_has_private_offering_preview;
  }
  get emptyFollowing() {
    const route = this.router.currentRoute;
    return route?.name === "discovery.latest" && route.queryParams?.svdex_topics === "following" &&
      this.args.outletArgs.model?.list?.topics?.length === 0;
  }
  <template>
    {{#if this.securitiesDirectory}}
      <SecuritiesDirectory @list={{@outletArgs.model.list}} @context={{@outletArgs.model}} />
    {{else if this.emptyFollowing}}
      <DEmptyState @title="No updates from your follows" @body="Follow companies, funds, and people from their profiles to see new posts here." />
    {{else}}
      {{#if this.feedPreview}}
        <div class="svdex-feed-restricted-preview">
          <RestrictedDealLink @label="Request access to private offerings" @text="Request access to private offerings" />
        </div>
      {{/if}}
      {{yield}}
    {{/if}}
  </template>
}
