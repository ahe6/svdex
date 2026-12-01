import { ProfileHeading } from "./svdex-profile-identity.gjs";
import { eq } from "truth-helpers";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { service } from "@ember/service";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { concat, fn, get, hash } from "@ember/helper";
import ComboBox from "discourse/select-kit/components/combo-box";
import MultiSelect from "discourse/select-kit/components/multi-select";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import CatalogProposalAction from "./svdex-catalog-proposal.gjs";
import DirectMessageButton from "./svdex-direct-message-button.gjs";
import CompanyProfileSummary from "./svdex-company-profile-summary.gjs";
import PersonProfileSummary from "./svdex-person-profile-summary.gjs";
import FollowEntity from "./svdex-follow-entity.gjs";

class CompanyEditor extends Component {
  @tracked values;
  @tracked saving = false;
  changedFields = new Set();
  changedFacts = new Set();
  constructor() {
    super(...arguments);
    const data = this.args.model.data;
    this.values = { ...data.profile, description: data.description, official_username: data.editor.official_username || "", facts: { ...data.editor.facts },
      manager_ids: (data.company?.fund_managers || []).map(manager => manager.id),
      key_people: (data.editor.facts.profile_key_people || []).filter(entry => entry?.profile_id).map(entry => ({ ...entry })) };
  }
  get kind() { return this.args.model.data.profile.kind; }
  get editLabel() { return this.kind === "people" ? "Edit person" : this.kind === "funds" ? "Edit fund" : "Edit company"; }
  get fields() { const fields = [{ key: "name", label: this.kind === "people" ? "Name" : this.kind === "funds" ? "Fund name" : "Company name" }, { key: "summary", label: this.kind === "people" ? "Background" : "Summary" }, { key: "official_username", label: "Official account username (optional)" }]; return this.args.model.data.profile.content_managed ? fields.slice(2) : fields; }
  get facts() {
    if (this.args.model.data.profile.content_managed) return [];
    if (this.kind === "people") return [
      { key: "role", label: "Current title" },
      { key: "past_affiliations", label: "Past affiliations (one per line)", multiline: true },
      { key: "focus", label: "Focus" },
      { key: "location", label: "Location" },
      { key: "birth_year", label: "Birth year or range", placeholder: "1980–1984" },
      { key: "birth_year_source", label: "Birth year source (public HTTPS URL)", type: "url" },
      { key: "net_worth", label: "All-Time Money (USD)", placeholder: "$100k+ or $1,250,000" },
      { key: "net_worth_source", label: "Net worth source (public HTTPS URL)" },
      { key: "net_worth_date", label: "Estimate date", type: "date" },
      { key: "net_worth_basis", label: "Estimate basis" },
    ];
    if (this.kind === "funds") return [{key:"aum_usd",label:"AUM (USD)",min:0,type:"number"},{key:"strategy_focus",label:"Strategy"},{key:"vintage_year",label:"Vintage year",type:"number",min:1800},{key:"fund_life",label:"Fund life"},{key:"headquarters_country",label:"Location"}];
    const editor = this.args.model.data.editor;
    return [
      { key: "sector_tag_id", label: "Sector", choices: editor.sectors },
      { key: "last_valuation_usd", label: "Last valuation (USD)", min: 1, type: "number" },
      { key: "total_funding_usd", label: "Total funding (USD)", min: 0, type: "number" },
      { key: "headquarters_country", label: "Location" },
      { key: "stage", label: "Stage", choices: editor.stages },
    ];
  }
  get people() { return this.args.model.data.editor.people; }
  get managers() { return this.args.model.data.editor.managers; }
  get linkedPeople() {
    return this.values.key_people.map(entry => ({ ...entry,
      name: this.people?.find(person => person.id === Number(entry.profile_id))?.name || entry.name || "Unavailable profile" }));
  }
  get availablePeople() {
    const ids = new Set(this.values.key_people.map(entry => Number(entry.profile_id)));
    return this.people?.filter(person => !ids.has(person.id));
  }
  @action update(key, event) {
    this.changedFields.add(key);
    this.values = { ...this.values, [key]: event.target.value };
  }
  @action chooseFact(key, value) {
    this.changedFacts.add(key);
    this.values = { ...this.values, facts: { ...this.values.facts, [key]: value } };
  }
  @action updateFact(key, event) { this.chooseFact(key, event.target.value); }
  @action setAffiliation(event) { this.chooseFact("svdex_affiliated", event.target.checked); }
  @action setManagers(manager_ids) {
    this.changedFields.add("manager_ids");
    this.values = { ...this.values, manager_ids };
  }
  updatePeople(key_people) {
    this.changedFields.add("key_people");
    this.values = { ...this.values, key_people };
  }
  @action addPerson(id) {
    const profileId = Number(id);
    if (this.availablePeople.some(person => person.id === profileId)) {
      this.updatePeople([...this.values.key_people, { profile_id: profileId, role: "" }]);
    }
  }
  @action removePerson(id) { this.updatePeople(this.values.key_people.filter(entry => entry.profile_id !== id)); }
  @action updatePersonRole(id, event) {
    this.updatePeople(this.values.key_people.map(entry => entry.profile_id === id ? { ...entry, role: event.target.value } : entry));
  }
  @action async save() {
    this.saving = true;
    try {
      const profile = Object.fromEntries([...this.changedFields].map(key => [key, this.values[key]]));
      if (this.changedFacts.size) profile.facts = Object.fromEntries([...this.changedFacts].map(key => [key, this.values.facts[key]]));
      if (Object.keys(profile).length === 0) return this.args.closeModal();
      const data = await ajax(`${this.args.model.data.profile.api_path}.json`, { type: "PUT", contentType: "application/json", data: JSON.stringify({ profile }) });
      this.args.model.saved(data);
      this.args.closeModal();
    } catch (error) { popupAjaxError(error); }
    finally { this.saving = false; }
  }
  <template>
    <DModal @title={{if @model.data.profile.content_managed "Manage account" this.editLabel}} @closeModal={{@closeModal}} class="svdex-profile-editor">
      <:body>
        {{#each this.fields as |field|}}
          <div class="control-group">
            <label for="company-profile-{{field.key}}">{{field.label}}</label>
            {{#if (eq field.key "summary")}}
              <textarea id="company-profile-summary" rows="4" maxlength="180" value={{this.values.summary}}
                disabled={{this.saving}} {{on "input" (fn this.update "summary")}}></textarea>
            {{else}}
              <input id="company-profile-{{field.key}}" value={{get this.values field.key}} maxlength="120"
                disabled={{this.saving}} {{on "input" (fn this.update field.key)}} />
            {{/if}}
          </div>
        {{/each}}
        {{#unless @model.data.profile.content_managed}}
          <div class="control-group">
            <label for="entity-profile-description">{{if (eq this.kind "people") "Biography" "About"}}</label>
            <textarea id="entity-profile-description" rows="5" maxlength="2400" value={{this.values.description}}
              disabled={{this.saving}} {{on "input" (fn this.update "description")}}></textarea>
          </div>
        {{/unless}}
        {{#each this.facts as |field|}}
          <div class="control-group">
            <label for="company-profile-{{field.key}}">{{field.label}}</label>
            {{#if field.choices}}
              <ComboBox @id={{concat "company-profile-" field.key}} @content={{field.choices}} @value={{get this.values.facts field.key}}
                @onChange={{fn this.chooseFact field.key}} @options={{hash headerAriaLabel=field.label clearable=true}} />
            {{else if field.multiline}}
              <textarea id="company-profile-{{field.key}}" maxlength="1000" rows="4"
                value={{get this.values.facts field.key}} disabled={{this.saving}} {{on "input" (fn this.updateFact field.key)}}></textarea>
            {{else}}
              <input id="company-profile-{{field.key}}" type={{or field.type "text"}} min={{field.min}} max={{if (eq field.type "number") (or field.max "9007199254740991")}} step={{if (eq field.type "number") "1"}} placeholder={{field.placeholder}} value={{get this.values.facts field.key}} disabled={{this.saving}} {{on "input" (fn this.updateFact field.key)}} />
            {{/if}}
          </div>
        {{/each}}
        {{#if this.managers}}
          <div class="control-group">
            <label for="svdex-fund-managers">Fund managers</label>
            <MultiSelect @id="svdex-fund-managers" @content={{this.managers}} @value={{this.values.manager_ids}}
              @onChange={{this.setManagers}} @options={{hash headerAriaLabel="Fund managers" filterable=true}} />
          </div>
          <label class="svdex-filter-checkbox">
            <input type="checkbox" checked={{this.values.facts.svdex_affiliated}} disabled={{this.saving}} {{on "change" this.setAffiliation}} />
            <span>SVDEX-affiliated</span>
          </label>
        {{/if}}
        {{#if this.people}}
          <fieldset class="svdex-profile-editor-people">
            <legend>Key people</legend>
            {{#each this.linkedPeople key="profile_id" as |person|}}
              <div class="svdex-profile-editor-person">
                <label for="key-person-{{person.profile_id}}">{{person.name}}</label>
                <input id="key-person-{{person.profile_id}}" value={{person.role}} placeholder="Role (optional)" maxlength="120"
                  disabled={{this.saving}} {{on "input" (fn this.updatePersonRole person.profile_id)}} />
                <DButton class="btn-flat" @icon="xmark" @translatedAriaLabel={{concat "Remove " person.name}} @disabled={{this.saving}}
                  @action={{fn this.removePerson person.profile_id}} />
              </div>
            {{/each}}
            <ComboBox @id="company-profile-add-key-person" @content={{this.availablePeople}} @onChange={{this.addPerson}} @options={{hash translatedNone="Add a person" headerAriaLabel="Add a person" filterable=true}} />
          </fieldset>
        {{/if}}
      </:body>
      <:footer><DButton @translatedLabel="Save changes" @action={{this.save}} @disabled={{this.saving}} class="btn-primary" /><DButton @translatedLabel="Cancel" @action={{@closeModal}} /></:footer>
    </DModal>
  </template>
}
const ProfileTools = <template>
  {{#if @data.topics_url}}
    <DButton class={{if @quiet "btn-flat"}} @href={{@data.topics_url}} @translatedLabel="Related topics" @icon="list" />
  {{/if}}
  {{#if (and @data.account (not @data.person))}}
    <DButton class={{if @quiet "btn-flat"}} @href={{@data.account.activity_url}} @translatedLabel="Official account activity" />
  {{/if}}
  {{#if @data.profile.content_managed}}
    <CatalogProposalAction class={{if @quiet "btn-flat"}} @kind={{@data.profile.kind}} @id={{@data.profile.slug}} />
  {{/if}}
  {{#if @data.editor}}
    <DButton class={{if @quiet "btn-flat"}} @icon={{if @quiet "pencil"}} @action={{@edit}}
      @translatedLabel={{if @data.profile.content_managed "Manage account" @editLabel}} />
  {{/if}}
</template>;

export default class IndependentCompany extends Component {
  @service modal;
  @service site;
  @tracked updated;
  get data() { return this.updated || this.args.model; }
  @action saved(data) { this.updated = data; }
  get paragraphs() {
    const description = this.data.description || this.data.profile.summary || "";
    return description.split(/\r?\n\s*\r?\n/).map(paragraph => paragraph.trim()).filter(Boolean);
  }
  get personMeta() {
    const person = this.data.person;
    return person && [person.role, person.location].filter(Boolean).join(" · ");
  }
  get personAccount() { return this.data.person ? this.data.account : null; }
  get keyPeopleInHeader() { return this.data.profile.kind === "companies"; }
  get editLabel() { return this.data.profile.kind === "people" ? "Edit person" : this.data.profile.kind === "funds" ? "Edit fund" : "Edit company"; }
  @action edit() { this.modal.show(CompanyEditor, { model: { data: this.data, saved: this.saved } }); }
  <template>
    <div class="user-main user-summary-page">
      <div class="svdex-independent-company-header">
        <ProfileHeading @profile={{this.data.profile}} @byline={{this.personMeta}}
          @keyPeople={{if this.keyPeopleInHeader this.data.company.key_people}}>
          <:actions>
            <FollowEntity @tagUrl={{this.data.topics_url}} />
            {{#if this.personAccount.chat_username}}
              <DirectMessageButton class="btn-default svdex-person-contact" @username={{this.personAccount.chat_username}} @icon="comment"
                @title={{concat "Message " this.data.profile.name}} />
            {{else if this.personAccount.profile_url}}
              <DButton class="svdex-person-contact" @href={{this.personAccount.profile_url}} @translatedLabel="User profile"
                @translatedAriaLabel="User profile" @icon="user" />
            {{/if}}
            {{#if this.site.desktopView}}
              <ProfileTools @data={{this.data}} @edit={{this.edit}} @editLabel={{this.editLabel}} />
            {{/if}}
          </:actions>
        </ProfileHeading>
      </div>
      <div class="user-content">
        {{#if this.data.person}}
          {{#if this.paragraphs.length}}
            <div class="svdex-profile-description">{{#each this.paragraphs as |paragraph|}}<p>{{paragraph}}</p>{{/each}}</div>
          {{/if}}
          <PersonProfileSummary @data={{this.data}} />
        {{else}}
          <CompanyProfileSummary @data={{this.data}} @paragraphs={{this.paragraphs}} @keyPeopleInHeader={{this.keyPeopleInHeader}} />
        {{/if}}
      </div>
      {{#if this.site.mobileView}}
        <div class="svdex-independent-company-actions svdex-profile-tools" role="group" aria-label="Profile actions">
          <ProfileTools @data={{this.data}} @edit={{this.edit}} @editLabel={{this.editLabel}} @quiet={{true}} />
        </div>
      {{/if}}
    </div>
  </template>
}
