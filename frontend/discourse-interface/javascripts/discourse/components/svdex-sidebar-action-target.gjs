import Component from "@glimmer/component";
import { concat, fn } from "@ember/helper";
import { action } from "@ember/object";
import { service } from "@ember/service";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import willDestroy from "@ember/render-modifiers/modifiers/will-destroy";

export default class SidebarActionTarget extends Component {
  @service("svdex-sidebar-actions") sidebarActions;

  @action setTarget(kind, element) { this.sidebarActions[kind] = element; }
  @action clearTarget(kind, element) {
    if (this.sidebarActions[kind] === element) this.sidebarActions[kind] = null;
  }

  <template>
    <div class={{concat "svdex-sidebar-" @kind}}
      {{didInsert (fn this.setTarget @kind)}} {{willDestroy (fn this.clearTarget @kind)}}></div>
  </template>
}
