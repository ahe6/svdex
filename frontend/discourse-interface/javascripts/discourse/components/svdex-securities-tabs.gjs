import Component from "@glimmer/component";
import ViewMenu from "./svdex-view-menu.gjs";
import { service } from "@ember/service";
import { companyBrowseViews, fundBrowseContext } from "../lib/svdex-securities-urls";

export default class SecuritiesTabs extends Component {
  @service router;
  @service currentUser;
  @service site;
  @service siteSettings;

  get active() { return this.args.owned ? "owned" : this.args.offerings ? "offerings" : "all"; }
  get context() { return fundBrowseContext(this.router.currentRoute); }
  get views() {
    return companyBrowseViews(this.site, this.siteSettings, { ...this.context, signedIn: this.currentUser, mobile: this.site.mobileView });
  }
  get selected() { return this.views.find(view => view.key === this.active); }
  get label() { return this.context.fund ? "Funds views" : "Companies views"; }

  <template>
    {{#if (and this.site.mobileView (or @mobile @mobileOnly) this.selected)}}
      <ViewMenu @label={{this.label}} @selected={{this.selected}} @views={{this.views}} @class="svdex-directory-view-menu" />
    {{else if (and this.site.desktopView (not @mobileOnly))}}
      <nav class="svdex-deal-view-bar svdex-company-view-tabs" aria-label={{this.label}}>
        <ul class="nav nav-pills">
          {{#each this.views as |view|}}
            <li><a href={{view.url}} aria-current={{if (eq this.active view.key) "page"}}>{{view.label}}</a></li>
          {{/each}}
        </ul>
      </nav>
    {{/if}}
  </template>
}
