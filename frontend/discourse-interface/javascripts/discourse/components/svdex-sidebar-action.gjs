import Component from "@glimmer/component";
import { service } from "@ember/service";

export default class SidebarAction extends Component {
  @service("svdex-sidebar-actions") sidebarActions;

  get target() { return this.sidebarActions[this.args.kind]; }

  <template>
    {{#if this.target}}
      {{#in-element this.target insertBefore=null}}
        {{yield}}
      {{/in-element}}
    {{else}}
      {{yield}}
    {{/if}}
  </template>
}
