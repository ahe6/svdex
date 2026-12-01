import Component from "@glimmer/component";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { eq } from "truth-helpers";
import FilterGroup from "./svdex-filter-group.gjs";
import QuickFilter from "./svdex-quick-filter.gjs";

export default class FilterFacet extends Component {
  get choices() { return this.args.choices || []; }

  get useDropdown() { return this.args.dropdown || this.choices.length > 6; }

  @action select(id) {
    if (id !== this.args.value) this.args.onChange(id);
    else if (!this.args.required) this.args.onChange(null);
  }

  <template>
    {{#if this.choices.length}}
      <FilterGroup @label={{@label}}>
        {{#if this.useDropdown}}
          <QuickFilter @label={{@label}} @placeholder="Any" @choices={{this.choices}} @value={{@value}} @onChange={{this.select}}
            @filterable={{@filterable}} @required={{@required}} />
        {{else}}
          {{#each this.choices as |choice|}}
            <button type="button" class="btn btn-flat svdex-filter-option" aria-pressed={{if (eq choice.id @value) "true" "false"}}
              {{on "click" (fn this.select choice.id)}}>
              <span class="svdex-filter-option-marker" aria-hidden="true"></span>
              <span>{{choice.name}}</span>
            </button>
          {{/each}}
        {{/if}}
      </FilterGroup>
    {{/if}}
  </template>
}
