import { concat, fn } from "@ember/helper";
import { on } from "@ember/modifier";
import DMenu from "discourse/float-kit/components/d-menu";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import dIcon from "discourse/ui-kit/helpers/d-icon";

export default <template>
  <DMenu @autofocus={{true}} @identifier="list-control-toggle-link" @modalForMobile={{true}}
    @ariaLabel={{concat @label ": " @selected.label}} class={{@class}}>
    <:trigger>
      <span class="list-control-toggle-link__text">{{@selected.label}}</span>
      {{dIcon "discourse-chevron-expand"}}
    </:trigger>
    <:content as |menu|>
      <DDropdownMenu aria-label={{@label}} as |dropdown|>
        {{#each @views as |view|}}
          <dropdown.item>
            <a class="btn btn-flat" href={{view.url}} aria-current={{if (eq @selected.key view.key) "page"}}
              {{on "click" (fn menu.close)}}>{{view.label}}</a>
          </dropdown.item>
        {{/each}}
      </DDropdownMenu>
    </:content>
  </DMenu>
</template>;
