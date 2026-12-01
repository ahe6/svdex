import Component from "@glimmer/component";
import { action } from "@ember/object";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";

export default class DiscoveryTargetPicker extends Component {
  @tracked term = "";
  @tracked results;
  @tracked searching = false;
  @tracked failed = false;
  sequence = 0;

  @action input(event) {
    this.term = event.target.value;
    this.sequence++;
    this.searching = false;
    this.results = undefined;
    this.args.onSelect(null);
  }

  @action async search() {
    const term = this.term.trim();
    if (!term) return;
    const sequence = ++this.sequence;
    this.searching = true;
    this.failed = false;
    try {
      const { items } = await ajax("/discovery-reports/targets.json", { data: { kind: this.args.kind, q: term } });
      if (sequence === this.sequence && !this.isDestroying) this.results = items;
    } catch {
      if (sequence === this.sequence && !this.isDestroying) this.failed = true;
    } finally {
      if (sequence === this.sequence && !this.isDestroying) this.searching = false;
    }
  }

  @action keydown(event) {
    if (event.key === "Enter") {
      event.preventDefault();
      this.search();
    }
  }

  @action select(item) {
    this.args.onSelect(item);
    this.term = item.name;
    this.results = undefined;
  }

  <template>
    <div class="control-group svdex-discovery-picker">
      <label for={{@id}}>{{@label}}</label>
      <div class="svdex-section-actions">
        <input id={{@id}} type="search" maxlength="120" value={{this.term}} {{on "input" this.input}} {{on "keydown" this.keydown}} />
        <DButton class="btn-default" @translatedLabel="Search" @action={{this.search}} @disabled={{this.searching}} />
      </div>
      {{#if @selected}}<p class="svdex-form-note" role="status">Matched {{@selected.name}}</p>{{/if}}
      {{#if this.failed}}<p role="alert">Search failed. Please try again.</p>{{/if}}
      {{#if this.results}}
        <ul class="svdex-discovery-matches">
          {{#each this.results as |item|}}
            <li>
              <DButton class="btn-flat" @translatedLabel={{item.name}} @action={{fn this.select item}} @disabled={{if @onlyOpen item.closed false}} />
              {{#if (eq @kind "issuer")}}<span>{{if (eq item.kind "fund") "Fund vehicle" "Company"}}</span>{{/if}}
              {{#if item.closed}}<span>Discovery window closed</span>{{/if}}
            </li>
          {{else}}
            <li>No matches found.</li>
          {{/each}}
        </ul>
      {{/if}}
    </div>
  </template>
}
