import Component from "@glimmer/component";
import { concat, fn, hash } from "@ember/helper";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import { and, eq, not, or } from "truth-helpers";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DModalCancel from "discourse/ui-kit/d-modal-cancel";
import ComboBox from "discourse/select-kit/components/combo-box";
import { formatUsdAmount } from "../lib/svdex-financial-format";

class CompanySelect extends ComboBox {
  async search(filter) {
    const name = filter?.trim();
    if (!name || name.length > 120) return [];

    const data = { name, kind: "companies", order: "username", asc: true };
    try {
      if (this.independent) {
        const { profiles } = await ajax("/company-profiles.json", { data });
        return profiles.map(({ profile }) => ({ id: `profile-${profile.id}`, name: profile.name }));
      }
      const { directory_items } = await ajax("/listings/company-directory.json", { data });
      return directory_items.map(({ user }) => ({ id: `account-${user.id}`, name: user.name || user.username }));
    } catch {
      if (!this.isDestroying && this.selectKit.filter?.trim() === name) this.addError("Couldn’t load companies. Try again.");
      return [];
    }
  }
}

export default class MarketTopicForm extends Component {
  @service dialog;
  @service siteSettings;
  @tracked permissions;
  @tracked failed = false;
  @tracked title = "";
  @tracked security = "";
  @tracked amount = "";
  @tracked exemption = "";
  @tracked description = "";
  @tracked saving = false;
  @tracked shareVerification = false;
  @tracked company = this.args.model.target ? { id: this.args.model.target, name: this.args.model.name } : null;
  request = 0;

  get bid() { return this.args.model.side === "buy"; }
  get label() { return this.bid ? "Bid" : "Ask"; }
  get exemptions() { return this.permissions?.ask_exemptions ?? []; }
  get selectedExemption() { return this.exemptions.find(option => option.id === this.exemption); }
  get canPost() { return this.bid ? this.permissions?.can_post_public : this.exemptions.some(option => option.available); }
  get verifiedTier() {
    if (!this.selectedExemption?.restricted) return this.permissions?.shareable_verification_tiers?.[this.args.model.side];
  }
  get verifiedAmount() { return formatUsdAmount(this.verifiedTier); }
  get selectedCompanies() { return this.company ? [this.company] : []; }
  get marketUrl() { return `/listings/market-topics/${this.company.id}.json`; }
  get canSubmit() {
    return !this.saving && this.company && this.canPost && this.amount.trim() && (this.bid || this.selectedExemption?.available) &&
      this.title.trim().length >= this.siteSettings.min_topic_title_length &&
      this.description.trim().length >= this.siteSettings.min_first_post_length;
  }

  @action async load() {
    const request = ++this.request;
    this.failed = false;
    this.permissions = null;
    this.shareVerification = false;
    this.exemption = "";
    if (!this.company) return;

    try {
      const permissions = (this.company.id === this.args.model.target && this.args.model.permissions) || await ajax(this.marketUrl);
      if (this.isDestroying || request !== this.request) return;
      this.permissions = permissions;
    } catch {
      if (!this.isDestroying && request === this.request) this.failed = true;
    }
  }

  @action chooseCompany(_id, company) {
    this.company = company;
    this.load();
  }

  @action setField(field, event) { this[field] = event.target.value; }
  @action changeExemption(event) {
    this.exemption = event.target.value;
    if (this.selectedExemption?.restricted) this.shareVerification = false;
  }
  @action changeVerificationSharing(event) { this.shareVerification = event.target.checked; }

  @action async submit(event) {
    event.preventDefault();
    if (!this.canSubmit) return;
    this.saving = true;
    try {
      const { url, pending } = await ajax(this.marketUrl, { type: "POST", data: {
        side: this.args.model.side, title: this.title.trim(), description: this.description.trim(),
        security: this.security.trim(), amount: this.amount.trim(),
        ...(!this.bid && { exemption: this.exemption }),
        ...(this.shareVerification && this.verifiedTier && { share_verified_tier: this.verifiedTier }),
      } });
      this.args.closeModal();
      if (pending) {
        this.dialog.alert({ message: "Your post was submitted for review." });
      } else {
        this.args.model.onPost?.(url);
      }
    } catch (error) {
      popupAjaxError(error);
    } finally {
      if (!this.isDestroying) this.saving = false;
    }
  }

  <template>
    <DModal @tagName="form" @title={{concat "Place " this.label}} @closeModal={{@closeModal}}
      class="svdex-record-form" {{on "submit" this.submit}}>
      <:body>
        <div {{didInsert this.load}}>
          {{#if @model.target}}
            <h3>{{@model.name}}</h3>
          {{else}}
            <div class="control-group svdex-interest-company">
              <label for="svdex-interest-company-header">Company</label>
              <CompanySelect @id="svdex-interest-company" @independent={{@model.independent}}
                @content={{this.selectedCompanies}} @value={{this.company.id}} @onChange={{this.chooseCompany}}
                @options={{hash translatedNone="Select a company" headerAriaLabel="Company" filterable=true
                  translatedFilterPlaceholder="Search by company name" autoInsertNoneItem=false limitMatches=10 disabled=this.saving}} />
            </div>
          {{/if}}
          {{#if this.failed}}
            <p role="alert">Posting options could not be loaded.</p>
            <DButton class="btn-flat" @translatedLabel="Try again" @action={{this.load}} />
          {{else if this.company}}
            {{#unless this.permissions}}
              <p class="svdex-form-note" role="status">Loading posting options…</p>
            {{else unless this.canPost}}
              <p role="status">Posting a {{if this.bid "bid" "ask"}} is currently unavailable for your account.</p>
            {{/unless}}
          {{/if}}
          <p class="svdex-form-description">
            {{#if this.selectedExemption.restricted}}
              Approved members can see this ask, your username, and its amount.
            {{else}}
              This post and your username will be public. Any amount you enter goes into the {{if @model.fund "fund’s" "company’s"}} interest total.
            {{/if}}
          </p>
          <div class="control-group">
            <label for="svdex-market-title">Title</label>
            <input id="svdex-market-title" required minlength={{this.siteSettings.min_topic_title_length}}
              maxlength={{this.siteSettings.max_topic_title_length}} value={{this.title}} {{on "input" (fn this.setField "title")}} />
          </div>
          <div class="control-group">
            <label for="svdex-market-security">Security (optional)</label>
            <input id="svdex-market-security" maxlength="120" placeholder="Series A preferred"
              value={{this.security}} {{on "input" (fn this.setField "security")}} />
          </div>
          <div class="control-group">
            <label for="svdex-market-amount">Amount (USD)</label>
            <input id="svdex-market-amount" required maxlength="50" placeholder="250000 or 250000–500000"
              value={{this.amount}} {{on "input" (fn this.setField "amount")}} />
          </div>
          {{#unless this.bid}}
            <div class="control-group">
              <label for="svdex-market-exemption">Exemption</label>
              <select id="svdex-market-exemption" required disabled={{or this.saving (not this.canPost)}} {{on "change" this.changeExemption}}>
                <option value="" selected={{eq this.exemption ""}} disabled>Select an exemption</option>
                {{#each this.exemptions key="id" as |exemption|}}
                  <option value={{exemption.id}} disabled={{not exemption.available}} selected={{eq this.exemption exemption.id}}>{{exemption.label}}{{if (and exemption.restricted (not exemption.available)) " (private access required)"}}</option>
                {{/each}}
              </select>
            </div>
          {{/unless}}
          <div class="control-group">
            <label for="svdex-market-description">Terms</label>
            <textarea id="svdex-market-description" rows="4" required minlength={{this.siteSettings.min_first_post_length}}
              maxlength="4000" value={{this.description}} {{on "input" (fn this.setField "description")}}
              placeholder="Include the security, size, and price or valuation if known."></textarea>
          </div>
          {{#if this.verifiedTier}}
            <label class="svdex-form-consent">
              <input type="checkbox" checked={{this.shareVerification}} disabled={{this.saving}} {{on "change" this.changeVerificationSharing}} />
              <span>Show a public {{this.verifiedAmount}}+ verified badge for {{if this.bid "my buying capacity" "my holdings in this company"}} on this post</span>
            </label>
          {{/if}}
        </div>
      </:body>
      <:footer>
        <DButton class="btn-primary" @type="submit" @translatedLabel={{concat "Post " (if this.bid "bid" "ask")}} @disabled={{not this.canSubmit}} />
        <DModalCancel @close={{@closeModal}} />
      </:footer>
    </DModal>
  </template>
}
