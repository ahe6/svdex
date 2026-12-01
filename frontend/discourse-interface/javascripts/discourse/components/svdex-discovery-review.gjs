import Component from "@glimmer/component";
import { service } from "@ember/service";
import { action } from "@ember/object";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { helper } from "@ember/component/helper";
import { on } from "@ember/modifier";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DiscoveryTargetPicker from "./svdex-discovery-target-picker.gjs";

const statuses = {
  submitted: "Submitted", in_review: "In review", accepted: "Accepted",
  duplicate: "Duplicate", disputed: "Disputed", declined: "Declined",
};

const statusLabel = helper(([status]) => statuses[status] ?? status);

class ReviewReport extends Component {
  @tracked match;
  @tracked saving = false;
  @tracked error;
  @tracked status = "in_review";
  @tracked reason = "";
  @tracked cutoff = "";
  @tracked cap = "";

  @action select(item) { this.match = item; }
  @action input(event) { this[event.target.name] = event.target.value; }
  @action async save() {
    if (this.saving) return;
    this.saving = true;
    this.error = null;
    try {
      const report = this.args.report;
      const review = { status: this.status, reason: this.reason, target_key: this.match?.id,
        cutoff_at: this.cutoff ? new Date(this.cutoff).toISOString() : undefined, carry_pool_bps: this.cap };
      const updated = await ajax(`/discovery-reports/${report.reference}.json`, { type: "PUT", data: { review } });
      this.args.onSave(updated);
    } catch (error) {
      this.error = error.jqXHR?.responseJSON?.errors?.join(" ") || "The review could not be saved.";
    } finally { this.saving = false; }
  }

  <template>
    <div class="svdex-report-review">
      <p>{{@report.description}}</p>
      {{#if @report.issuer_name}}<p>Issuer: {{@report.issuer_name}}</p>{{/if}}
      {{#if @report.security_class}}<p>Class: {{@report.security_class}}</p>{{/if}}
      {{#if @report.round_name}}<p>Round: {{@report.round_name}}</p>{{/if}}
      {{#if @report.source_url}}<p><a href={{@report.source_url}} target="_blank" rel="noopener noreferrer">Source</a></p>{{/if}}
      {{#if @report.target_key}}<p>Current match: {{@report.target_key}}</p>{{/if}}
      <DiscoveryTargetPicker @id="svdex-review-match" @label="Match a published record" @kind={{@report.kind}} @selected={{this.match}} @onSelect={{this.select}} />
      <label for="svdex-review-status">Decision</label>
      <select id="svdex-review-status" name="status" {{on "change" this.input}}>
        <option value="in_review">In review</option>
        <option value="accepted">Accept</option>
        <option value="duplicate">Mark duplicate</option>
        <option value="disputed">Mark disputed</option>
        <option value="declined">Decline</option>
      </select>
      <label for="svdex-review-cutoff">Cutoff for a new discovery window (your local time)</label>
      <input id="svdex-review-cutoff" name="cutoff" type="datetime-local" {{on "input" this.input}} />
      <label for="svdex-review-cap">Proposed cap in basis points of SVDEX sponsor carry (optional)</label>
      <input id="svdex-review-cap" name="cap" type="number" min="0" max="10000" step="1" {{on "input" this.input}} />
      <label for="svdex-review-reason">Review reason</label>
      <textarea id="svdex-review-reason" name="reason" maxlength="1000" {{on "input" this.input}}></textarea>
      {{#if this.error}}<p class="alert alert-error" role="alert">{{this.error}}</p>{{/if}}
      <DButton class="btn-primary" @translatedLabel="Save review" @disabled={{this.saving}} @action={{this.save}} />
      <DButton @translatedLabel="Back" @action={{@onBack}} />
      {{#if @report.review_events.length}}
        <h3>Review history</h3>
        <ul>
          {{#each @report.review_events as |event|}}<li>{{event.at}} · {{event.to}} · {{event.reason}}</li>{{/each}}
        </ul>
      {{/if}}
    </div>
  </template>
}

class DiscoveryReviewModal extends Component {
  @tracked reports = [];
  @tracked selected;
  @tracked loading = true;
  @tracked error;

  constructor() {
    super(...arguments);
    this.load();
  }

  @action async load() {
    this.selected = null;
    this.loading = true;
    this.error = null;
    try {
      const { items } = await ajax("/discovery-reports.json", { data: { staff: "1" } });
      if (!this.isDestroying) this.reports = items;
    } catch {
      if (!this.isDestroying) this.error = "Could not load submissions. Please try again.";
    } finally {
      if (!this.isDestroying) this.loading = false;
    }
  }

  @action select(report) { this.selected = report; }

  <template>
    <DModal @title="Directory and offering submissions" @closeModal={{@closeModal}}
      class="svdex-record-form svdex-discovery-review">
      <:body>
        {{#if this.selected}}
          <ReviewReport @report={{this.selected}} @onSave={{this.load}} @onBack={{this.load}} />
        {{else if this.loading}}
          <p role="status">Loading submissions…</p>
        {{else if this.error}}
          <p role="alert">{{this.error}}</p>
          <DButton @translatedLabel="Retry" @action={{this.load}} />
        {{else}}
          <ul class="svdex-report-history">
            {{#each this.reports as |report|}}
              <li>
                <strong>{{report.name}}</strong> · {{statusLabel report.status}}
                {{#if report.url}}<a href={{report.url}}>View record</a>{{/if}}
                <div><code>{{report.reference}}</code></div>
                <DButton @translatedLabel="Review" @action={{fn this.select report}} />
              </li>
            {{else}}
              <li>No submissions yet.</li>
            {{/each}}
          </ul>
        {{/if}}
      </:body>
    </DModal>
  </template>
}

export default class DiscoveryReview extends Component {
  @service currentUser;
  @service modal;

  @action open() { this.modal.show(DiscoveryReviewModal); }

  <template>
    {{#if this.currentUser.staff}}
      <DButton class="btn-default" @translatedLabel="Directory and offering submissions" @action={{this.open}} />
    {{/if}}
  </template>
}
