import Component from "@glimmer/component";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { service } from "@ember/service";
import SidebarSectionLinkButton from "discourse/components/sidebar/section-link-button";
import { i18n } from "discourse-i18n";

export default class SidebarCreateTopic extends Component {
  @service("svdex-sidebar-actions") sidebarActions;

  @action setOrigin(element) { this.origin = element; }
  @action create() {
    // Delegate to the native button so permissions, composer defaults and
    // route-specific actions still come from the owning feed.
    this.origin?.closest(".navigation-controls")?.querySelector("#create-topic")?.click();
  }

  <template>
    {{#if this.sidebarActions.create}}
      {{#if @outletArgs.canCreateTopic}}
        <span class="svdex-sidebar-create-origin" hidden {{didInsert this.setOrigin}}></span>
      {{/if}}
      {{#in-element this.sidebarActions.create insertBefore=null}}
        {{#if @outletArgs.canCreateTopic}}
          <SidebarSectionLinkButton @text={{i18n @outletArgs.createTopicLabel}} @icon="plus" @action={{this.create}} />
        {{/if}}
      {{/in-element}}
    {{/if}}
  </template>
}
