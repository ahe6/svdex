import Component from "@glimmer/component";
import { hash } from "@ember/helper";
import { LinkTo } from "@ember/routing";
import { on } from "@ember/modifier";
import { service } from "@ember/service";
import { eq } from "truth-helpers";
import SidebarSection from "discourse/components/sidebar/section";
import SidebarSectionLink from "discourse/components/sidebar/section-link";
import dIcon from "discourse/ui-kit/helpers/d-icon";

export default class OfferingWorkspaceNav extends Component {
  @service router;
  @service svdexBrowseReturn;

  get view() { return this.router.currentRoute?.queryParams.view || (this.args.offering ? "offerings" : "company"); }
  get company() { return this.args.company?.profile || this.args.offering?.issuer_profile; }
  get isFund() { return this.company?.kind === "funds"; }
  get navLabel() { return this.isFund ? "Fund navigation" : "Company navigation"; }
  get route() { return this.args.offering ? "securities-interest" : this.isFund ? "independent-fund" : "independent-company"; }
  get model() { return this.args.offering?.id || this.company.slug; }

  get links() {
    return [
      this.company?.url && {
        view: "company",
        label: "Profile",
        icon: "building",
        href: this.args.offering && this.company.url,
      },
      { view: "offerings", label: "Offerings", icon: "file-lines" },
      this.args.company?.company?.managed_funds_url && {
        view: "funds", label: "Funds", icon: "layer-group",
      },
      { view: "updates", label: "Updates", icon: "comments" },
      this.company?.id && { view: "people", label: "People", icon: "users" },
    ].filter(Boolean);
  }

  <template>
    {{#if @sidebar}}
      <nav class="svdex-issuer-sidebar" aria-label={{this.navLabel}}>
        <div class="sidebar-sections">
          <div class="sidebar-custom-sections">
            <SidebarSection @sectionName="svdex-issuer" @hideSectionHeader={{true}} @collapsable={{false}}>
              {{#each this.links key="view" as |link|}}
                <SidebarSectionLink @linkName={{link.view}} @content={{link.label}} @title={{link.label}}
                  @prefixType="icon" @prefixValue={{link.icon}} @href={{link.href}}
                  @route={{this.route}} @model={{this.model}} @query={{hash view=link.view}}
                  @currentWhen={{eq this.view link.view}} />
              {{/each}}
            </SidebarSection>
          </div>
          {{#if this.svdexBrowseReturn.link}}
            <a class="sidebar-row svdex-issuer-return" href={{this.svdexBrowseReturn.link.url}} {{on "click" this.svdexBrowseReturn.returnToOrigin}}>
              {{dIcon "arrow-left"}} {{this.svdexBrowseReturn.link.label}}
            </a>
          {{/if}}
        </div>
      </nav>
    {{else}}
      <nav class="svdex-issuer-inline-nav svdex-company-view-tabs svdex-deal-view-bar svdex-mobile-workspace-tabs" aria-label={{this.navLabel}}>
        <ul class="nav nav-pills">
          {{#each this.links key="view" as |link|}}
            <li>
              {{#if link.href}}
                <a href={{link.href}} title={{link.label}}><span>{{link.label}}</span></a>
              {{else}}
                <LinkTo @route={{this.route}} @model={{this.model}} @query={{hash view=link.view}}
                  title={{link.label}} aria-current={{if (eq this.view link.view) "page"}}><span>{{link.label}}</span></LinkTo>
              {{/if}}
            </li>
          {{/each}}
        </ul>
      </nav>
    {{/if}}
  </template>
}
