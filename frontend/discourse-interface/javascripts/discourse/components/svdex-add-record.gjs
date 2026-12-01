import Component from "@glimmer/component";
import SidebarSectionLinkButton from "discourse/components/sidebar/section-link-button";
import { service } from "@ember/service";
import { action } from "@ember/object";
import { tracked } from "@glimmer/tracking";
import { hash } from "@ember/helper";
import { on } from "@ember/modifier";
import { ajax } from "discourse/lib/ajax";
import DiscourseURL from "discourse/lib/url";
import ComboBox from "discourse/select-kit/components/combo-box";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DModalCancel from "discourse/ui-kit/d-modal-cancel";

const titles = { company: "Add company", fund: "Add fund", person: "Add person" };
const entityTypes = [
  { id: "company", name: "Company or fund manager" },
  { id: "fund", name: "Fund vehicle" },
];
const recordOptions = {
  company: "Company name", fund: "Fund name", person: "Person’s name",
};

class AddRecordModal extends Component {
  @tracked kind = this.args.model.kind;
  @tracked name = "";
  @tracked source = "";
  @tracked description = "";
  @tracked saving = false;
  @tracked error;
  @tracked receipt;
  reference = crypto.randomUUID();

  get acceptsFunds() { return this.args.model.kind === "company"; }
  get nameLabel() { return recordOptions[this.kind]; }
  entityTypes = entityTypes;

  @action input(event) { this[event.target.name] = event.target.value; }
  @action setKind(kind) { this.kind = kind; }
  @action async submit(event) {
    event.preventDefault();
    if (this.receipt || this.saving) return;
    this.saving = true;
    this.error = null;
    try {
      const report = { reference: this.reference,
        name: this.name, source_url: this.source, description: this.description };
      this.receipt = await ajax("/discovery-reports.json", { type: "POST", data: { kind: this.kind, report } });
    } catch (error) {
      this.error = error.jqXHR?.responseJSON?.errors?.join(" ") || "Could not submit your request. Please try again.";
    } finally { this.saving = false; }
  }

  <template>
    <DModal @tagName="form" @title={{@model.title}} @closeModal={{@closeModal}}
      class="svdex-record-form svdex-add-record" {{on "submit" this.submit}}>
      <:body>
        {{#if this.error}}<p class="alert alert-error" role="alert">{{this.error}}</p>{{/if}}
        {{#if this.receipt}}
          <p role="status">Submitted for private review.</p>
          <p>Reference <code>{{this.receipt.reference}}</code></p>
        {{else}}
          <p class="svdex-form-description">Staff review these submissions privately. Share only information you’re permitted to disclose.</p>
          {{#if this.acceptsFunds}}
            <div class="control-group">
              <label for="svdex-add-entity-type">Entity type</label>
              <ComboBox @id="svdex-add-entity-type" @content={{this.entityTypes}} @value={{this.kind}} @onChange={{this.setKind}}
                @options={{hash translatedName="Entity type"}} />
            </div>
          {{/if}}
          <div class="control-group">
            <label for="svdex-discovery-name">{{this.nameLabel}}</label>
            <input id="svdex-discovery-name" type="text" name="name" required maxlength="120" value={{this.name}} {{on "input" this.input}} />
          </div>
          <div class="control-group">
            <label for="svdex-discovery-source">Source link (optional)</label>
            <input type="url" id="svdex-discovery-source" name="source" maxlength="1000" value={{this.source}} {{on "input" this.input}} />
          </div>
          <div class="control-group">
            <label for="svdex-discovery-description">{{if (eq this.kind "person") "Background and current role" "Details"}}</label>
            <textarea id="svdex-discovery-description" rows="4" name="description" required minlength="10" maxlength="4000" value={{this.description}} {{on "input" this.input}}></textarea>
          </div>
          <p class="svdex-form-note">An eligible discovery may qualify for future SVDEX sponsor carry if a program is approved.</p>
        {{/if}}
      </:body>
      <:footer>
        {{#if this.receipt}}
          <DButton class="btn-primary" @translatedLabel="Done" @action={{@closeModal}} />
        {{else}}
          <DButton class="btn-primary" @type="submit" @translatedLabel="Submit for review" @disabled={{this.saving}} />
          <DModalCancel @close={{@closeModal}} />
        {{/if}}
      </:footer>
    </DModal>
  </template>
}

export default class AddRecord extends Component {
  @service currentUser;
  @service modal;
  @service site;
  @service("svdex-sidebar-actions") sidebarActions;

  get title() { return titles[this.args.kind]; }

  @action open() {
    if (!this.currentUser) return DiscourseURL.routeTo("/login");
    return this.modal.show(AddRecordModal, { model: { kind: this.args.kind, title: this.title } });
  }

  <template>
    {{#if this.sidebarActions.create}}
      <SidebarSectionLinkButton @text={{this.title}} @icon="plus" @action={{this.open}} />
    {{else}}
      <DButton @icon="plus" @action={{this.open}} @translatedLabel={{if this.site.mobileView null this.title}}
        @translatedAriaLabel={{this.title}} @translatedTitle={{this.title}} class="btn-primary svdex-company-application" />
    {{/if}}
  </template>
}
