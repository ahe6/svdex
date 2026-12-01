import Component from "@glimmer/component";
import { action } from "@ember/object";
import { fn } from "@ember/helper";
import DMenu from "discourse/float-kit/components/d-menu";
import DButton from "discourse/ui-kit/d-button";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import dIcon from "discourse/ui-kit/helpers/d-icon";

export default class CompanyColumnMenu extends Component {
  get title() { return `Filter ${this.args.label}`; }
  get active() { return Boolean(this.args.filter.value); }
  get options() {
    const { reset, options, value: current } = this.args.filter;
    return [{ id: null, name: reset }, ...options].map(option => ({ ...option, selected: String(option.id ?? "") === String(current ?? "") }));
  }
  @action registerMenu(api) { this.menu = api; }
  @action choose(value) {
    this.menu?.close();
    this.args.filter.onChoose(value);
  }
  <template>
    <div class="directory-table__column-header" role="columnheader" ...attributes>
      <DMenu class="btn-flat header-contents svdex-company-column-trigger {{if this.active '--filtered'}}" @title={{this.title}} @onRegisterApi={{this.registerMenu}}>
        <:trigger><span class="text">{{@label}} {{dIcon "angle-down"}}</span></:trigger>
        <:content>
          <DDropdownMenu class="svdex-company-column-options" role="menu" aria-label={{@label}} as |dropdown|>
            {{#each this.options as |option|}}
              <dropdown.item><DButton @action={{fn this.choose option.id}} class={{if option.selected "-selected"}} role="menuitemradio" aria-checked={{if option.selected "true" "false"}}><span class="svdex-company-choice-mark">{{#if option.selected}}{{dIcon "check"}}{{/if}}</span><span>{{option.name}}</span></DButton></dropdown.item>
            {{/each}}
          </DDropdownMenu>
        </:content>
      </DMenu>
    </div>
  </template>
}
