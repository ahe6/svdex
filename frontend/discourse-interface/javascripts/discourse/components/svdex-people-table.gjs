import Component from "@glimmer/component";
import { concat, fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DResponsiveTable from "discourse/ui-kit/d-responsive-table";
import { i18n } from "discourse-i18n";
import DUserInfo from "discourse/ui-kit/d-user-info";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DirectoryReferencePreview from "./svdex-directory-reference-preview.gjs";
import ProfileIdentity from "./svdex-profile-identity.gjs";
import truncatedTooltip from "../lib/svdex-truncated-tooltip";
import openProfileRow from "../lib/svdex-open-profile-row";
import { directoryTrackStyle, orderDirectoryColumns } from "../lib/svdex-directory-columns";

const moneyLabel = "All-Time Money";
const PERSON_COLUMNS = [
  { key: "organizations", label: "Current affiliations" },
  { key: "roles", label: "Current roles" },
  { key: "history", label: "Past affiliations" },
  { key: "location", label: "Location" },
  { key: "age", label: "Age", sort: "svdex_age" },
  { key: "money", label: moneyLabel, sort: "svdex_net_worth" },
];

class NetWorthDetails extends Component {
  <template>
    <DModal @title={{moneyLabel}} @closeModal={{@closeModal}}>
      <:body>
        <p><strong>{{@model.name}}: {{@model.estimate.value}}</strong></p>
        <p>As of {{@model.estimate.date}}</p>
        <a href={{@model.estimate.source}} target="_blank" rel="noopener noreferrer">View source</a>
      </:body>
    </DModal>
  </template>
}
class PersonRow extends Component {
  @service modal;
  get person() { return this.args.item.person || this.args.item.user?.svdex_person || {}; }
  get name() { return this.args.item.profile?.name || this.args.item.user?.name || this.args.item.user?.username; }
  get profileUrl() { return this.args.item.profile?.url || `/u/${encodeURIComponent(this.args.item.user.username)}/summary`; }
  openProfile = openProfileRow;
  get facts() {
    const organizations = this.person.organizations || [];
    const history = this.person.past_affiliation_entries ?? (this.person.past_affiliations || []).map(name => ({ name }));
    const fields = {
      organizations: { organizations },
      roles: { roles: organizations.filter(organization => organization.role), value: this.person.role },
      history: { history },
      location: { value: this.person.location },
      age: { age: this.person.age },
      money: { estimate: this.person.net_worth },
    };
    return this.args.columns.map(column => ({ ...column, ...fields[column.key] }));
  }
  @action showEstimate() {
    this.modal.show(NetWorthDetails, { model: { name: this.name, estimate: this.person.net_worth } });
  }
  <template>
    <div class="directory-table__row svdex-profile-row-link" role="row" {{on "click" (fn this.openProfile this.profileUrl)}}>
      <div class="directory-table__cell" role="rowheader">
        {{#if @item.profile}}<ProfileIdentity @profile={{@item.profile}} />{{else}}<DUserInfo @headingLevel={{3}} @user={{@item.user}} class={{if @item.user.name "svdex-person-named"}}>
          {{#if @item.user.svdex_person_summary}}
            <span class="svdex-company-summary" {{truncatedTooltip @item.user.svdex_person_summary}}>{{@item.user.svdex_person_summary}}</span>
          {{/if}}
        </DUserInfo>{{/if}}
      </div>
      {{#each this.facts key="key" as |fact|}}
        <div class="directory-table__cell--user-field svdex-person-fact--{{fact.key}}" role="cell">
          <span class="directory-table__label"><span>{{fact.label}}</span></span>
          <div class="directory-table__value--user-field" {{truncatedTooltip fact.value}}>
            {{#if fact.roles.length}}
              {{#each fact.roles as |organization|}}
                <span class="svdex-person-role" {{truncatedTooltip organization.role fallback=organization.name}}>{{organization.role}}</span>
              {{/each}}
            {{else if fact.organizations.length}}
              {{#each fact.organizations as |organization|}}
                <a class="svdex-person-organization" href={{organization.url}} {{truncatedTooltip organization.name}}>{{organization.name}}</a>
              {{/each}}
            {{else if fact.history.length}}
              <DirectoryReferencePreview @entries={{fact.history}} @label={{fact.label}}
                @menuLabel={{concat "Show more past affiliations for " this.name}} />
            {{else if fact.estimate}}
              <DButton class="btn-link svdex-person-estimate" @translatedLabel={{fact.estimate.value}} @translatedTitle="View estimate source and date" @action={{this.showEstimate}} />
            {{else if fact.age}}
              <a href={{fact.age.source}} title="View birth year source" target="_blank" rel="noopener noreferrer">{{fact.age.value}}</a>
            {{else}}<span>{{or fact.value "—"}}</span>{{/if}}
          </div>
        </div>
      {{/each}}
    </div>
  </template>
}
export default class PeopleTable extends Component {
  get columns() {
    return orderDirectoryColumns(PERSON_COLUMNS, this.args.order, this.args.ascending);
  }
  get gridStyle() {
    return directoryTrackStyle(this.columns);
  }
  <template>
    <DResponsiveTable
      @ariaLabel="People"
      @className="svdex-people-table"
      @style={{this.gridStyle}}
      class="svdex-mobile-directory-scroll"
    >
      <:header>
        <div class="directory-table__column-header" role="columnheader"><span class="header-contents">{{i18n "svdex.people.person"}}</span></div>
        {{#each this.columns key="key" as |column|}}
          <div class="directory-table__column-header svdex-person-fact--{{column.key}}" role="columnheader" aria-sort={{column.sortDirection}}><span class="header-contents">{{column.label}}</span></div>
        {{/each}}
      </:header>
      <:body>{{#each @items as |item|}}<PersonRow @item={{item}} @columns={{this.columns}} />{{/each}}</:body>
    </DResponsiveTable>
  </template>
}
