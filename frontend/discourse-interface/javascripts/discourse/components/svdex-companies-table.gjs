import { trustHTML } from "@ember/template";
import { concat, fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { tracked } from "@glimmer/tracking";
import { and, not, notEq, or } from "truth-helpers";
import { avatarImg } from "discourse/lib/avatar-utils";
import { i18n } from "discourse-i18n";
import { modifier } from "ember-modifier";
import { service } from "@ember/service";
import Component from "@glimmer/component";
import DirectoryDetails from "./svdex-directory-details.gjs";
import DirectoryReferencePreview from "./svdex-directory-reference-preview.gjs";
import OrganizationReferences from "./svdex-organization-references.gjs";
import { directoryColumns, directoryFacts, directoryTrackStyle, orderDirectoryColumns, SCREENER_COLUMNS } from "../lib/svdex-directory-columns";
import { formatUsdCents } from "../lib/svdex-financial-format";
import dFormatDate from "discourse/ui-kit/helpers/d-format-date";
import truncatedTooltip from "../lib/svdex-truncated-tooltip";
import openProfileRow from "../lib/svdex-open-profile-row";
import DResponsiveTable from "discourse/ui-kit/d-responsive-table";
import DButton from "discourse/ui-kit/d-button";
import DUserInfo from "discourse/ui-kit/d-user-info";

// The native user-info markup supplies the directory typography. Organization
// identities open their summary directly; ordinary user links retain cards.
const companyProfileLinks = modifier((element, [url]) => {
  element.querySelectorAll("a[data-user-card]").forEach(link => {
    link.removeAttribute("data-user-card");
    link.href = url;
  });
});
// Use the native avatar renderer without inventing an account identity.
function companyLogo(profile) {
  return trustHTML(avatarImg({ size: "large", avatarTemplate: profile.logo_template, alt: "", title: profile.name }));
}

class CompanyRow extends Component {
  @service site;
  @tracked expanded = false;

  get company() { return this.args.item.company || this.args.item.user?.svdex_company || {}; }
  get name() { return this.args.item.profile?.name || this.args.item.user?.name || this.args.item.user?.username; }
  get facts() {
    const facts = directoryFacts(this.company, this.args.kind, this.args.includeInterest, this.args.columns);
    return facts.map(fact => {
      const cents = this.company.interest_totals?.[fact.side];
      if (!fact.side || cents == null) return fact;
      const exact = formatUsdCents(cents);
      const value = fact.value === "—" ? exact : fact.value;
      const minimum = this.company.interest_minimums?.[fact.side];
      return { ...fact, exact: minimum ? `At least ${exact}` : exact, value: minimum ? `≥${value}` : value,
        interestUrl: this.company.market_url && `${this.profileUrl}#${fact.side === "buy" ? "bids" : "asks"}` };
    });
  }
  get compactFacts() {
    return directoryFacts(this.company, this.args.kind, false).filter(fact => fact.key === "funding" && fact.value !== "—" &&
      !this.args.columns.some(column => column.key === fact.key));
  }
  get profileUrl() { return this.args.item.profile?.url || `/u/${encodeURIComponent(this.args.item.user.username)}/summary`; }
  @action toggleDetails() { this.expanded = !this.expanded; }
  @action openProfile(event) { openProfileRow(this.profileUrl, event); }

  <template>
    <div class="directory-table__row svdex-profile-row-link svdex-organization-row {{if this.expanded 'is-expanded'}}" role="row"
      {{on "click" this.openProfile}}>
      <div class="directory-table__cell" role="rowheader" {{companyProfileLinks this.profileUrl}}>
        {{#if @item.profile}}
          <div class="user-info small svdex-company-named svdex-company-profile-identity">
            <div class="user-image">
              <div class="user-image-inner"><a aria-hidden="true" tabindex="-1" href={{this.profileUrl}}>{{companyLogo @item.profile}}</a></div>
            </div>
            <div class="user-detail">
              <div class="name-line">
                <span class="name-wrapper" aria-level="3" role="heading" {{truncatedTooltip @item.profile.name}}>
                  <a href={{this.profileUrl}}><span class="name">{{@item.profile.name}}</span></a>
                </span>
                {{#if @item.profile.summary}}
                  <span class="svdex-company-summary" {{truncatedTooltip @item.profile.summary}}>{{@item.profile.summary}}</span>
                {{/if}}
              </div>
            </div>
          </div>
        {{else}}
          <DUserInfo @headingLevel={{3}} @user={{@item.user}} class={{if @item.user.name "svdex-company-named"}}>
            {{#if @item.user.svdex_company_summary}}
              <span class="svdex-company-summary" {{truncatedTooltip @item.user.svdex_company_summary}}>{{@item.user.svdex_company_summary}}</span>
            {{/if}}
          </DUserInfo>
        {{/if}}
        {{#if (and @screener (not this.site.mobileView) this.compactFacts.length)}}
          <DirectoryDetails @name={{this.name}}>
            {{#each this.compactFacts as |fact|}}
              <dt>{{fact.label}}</dt>
              <dd>{{#if fact.url}}<a href={{fact.url}}>{{fact.value}}</a>{{else}}{{fact.value}}{{/if}}</dd>
            {{/each}}
          </DirectoryDetails>
        {{/if}}
      </div>
      {{#each this.facts key="key" as |fact|}}
        <div class="directory-table__cell--user-field svdex-directory-fact svdex-directory-fact--{{fact.key}}" role="cell">
          <span class="directory-table__label"><span>{{fact.label}}</span></span>
          <div class="directory-table__value--user-field">
            {{#if (eq fact.key "activity")}}
              {{#if this.company.market_activity_at}}<time datetime={{this.company.market_activity_at}}>{{dFormatDate this.company.market_activity_at format="tiny"}}</time>{{else}}—{{/if}}
            {{else if (and fact.interestUrl (notEq fact.value "—"))}}
              <a href={{fact.interestUrl}} title={{fact.exact}}>{{fact.value}}</a>
            {{else if fact.people}}
              {{#if @screener}}
                <DirectoryReferencePreview @entries={{this.company.key_people}} @label="Key people"
                  @menuLabel={{concat "Show more key people for " this.name}} />
              {{else}}
                <OrganizationReferences @entries={{this.company.key_people}} @showRoles={{false}} @limit={{2}} @profileUrl={{this.profileUrl}} />
              {{/if}}
            {{else if fact.url}}<a href={{fact.url}}>{{fact.value}}</a>{{else}}{{fact.value}}{{/if}}
          </div>
        </div>
      {{/each}}
      {{#if (and this.site.mobileView (not @screener))}}
        <div class="svdex-organization-row__disclosure" role="cell">
          <DButton class="btn-flat" @icon={{if this.expanded "angle-up" "angle-down"}}
            @translatedLabel="Details"
            aria-expanded={{if this.expanded "true" "false"}} @action={{this.toggleDetails}} />
        </div>
      {{/if}}
    </div>
  </template>
}
export default class CompaniesTable extends Component {
  @service currentUser;
  @service site;
  @service siteSettings;
  get includeInterest() { return this.args.controller.isFund ? false : "buy"; }
  get gridStyle() {
    if (this.args.controller.screener) return directoryTrackStyle(this.columns);
    const identity = this.args.controller.isFund ? "minmax(18em, 3fr)" : "minmax(21em, 4fr)";
    return `grid-template-columns: ${identity} repeat(${this.columns.length}, minmax(min-content, 1fr));`;
  }
  get columns() {
    const { controller } = this.args;
    let columns;
    if (controller.screener) {
      columns = controller.isFund
        ? [
          { key: "strategy", label: "Strategy" },
          { key: "people", label: "Key People" },
          { key: "aum", label: "AUM", sort: "svdex_aum" },
          ...SCREENER_COLUMNS.filter(column => ["buy_interest", "activity"].includes(column.key)),
        ]
        : SCREENER_COLUMNS;
      if (!controller.isFund && controller.order === "svdex_total_funding") {
        columns = [...columns, { key: "funding", label: "Total funding", sort: "svdex_total_funding" }];
      }
    } else {
      columns = directoryColumns(controller.isFund ? "funds" : controller.kind, this.includeInterest);
    }
    if (this.site.mobileView) {
      columns = columns.map(column => column.key === "valuation" ? { ...column, label: "Valuation" } : column);
    }

    const fallback = controller.isFund ? "aum" : "valuation";
    return orderDirectoryColumns(columns, controller.order, controller.asc, fallback);
  }
  get identitySortDirection() {
    const controller = this.args.controller;
    return controller.order === "username" ? (controller.asc ? "ascending" : "descending") : null;
  }
  canSort = column => this.args.sortable !== false && column.sort && (!column.side || this.siteSettings.svdex_interest_enabled &&
    (this.siteSettings.svdex_interest_public_totals || (this.currentUser?.staff && this.siteSettings.svdex_interest_staff_preview)));

  @action changeSort(field) {
    const controller = this.args.controller;
    const asc = controller.order === field ? !controller.asc : field === "username";
    controller.updateOrderAndAsc(field, asc || null);
  }
  <template>
    <div class="svdex-companies-grid">
      <DResponsiveTable @ariaLabel={{if @controller.isFund "Funds" "Companies"}}
        @className={{concat "svdex-companies-table" (if @controller.screener " svdex-company-screener")}}
        @style={{this.gridStyle}} class={{if @controller.screener "svdex-mobile-directory-scroll"}}>
        <:header>
          <div class="directory-table__column-header" role="columnheader" aria-sort={{this.identitySortDirection}}>
            {{#if (eq @sortable false)}}
              <span class="header-contents">{{i18n @controller.identityKey}}</span>
            {{else}}
              <DButton class="btn-flat svdex-column-sort" @translatedLabel={{i18n @controller.identityKey}} @action={{fn this.changeSort "username"}} />
            {{/if}}
          </div>
          {{#each this.columns key="key" as |column|}}
            <div class="directory-table__column-header svdex-company-column--{{column.key}}" role="columnheader" aria-sort={{column.sortDirection}}>
              {{#if (this.canSort column)}}
                <DButton class="btn-flat svdex-column-sort" @translatedLabel={{column.label}} @action={{fn this.changeSort column.sort}} />
              {{else}}<span class="header-contents">{{column.label}}</span>{{/if}}
            </div>
          {{/each}}
        </:header>
        <:body>
          {{#each @items as |item|}}
            <CompanyRow @item={{item}} @kind={{if @controller.isFund "funds" @controller.kind}} @includeInterest={{this.includeInterest}}
              @screener={{@controller.screener}} @columns={{this.columns}} />
          {{/each}}
        </:body>
      </DResponsiveTable>
    </div>
  </template>
}
