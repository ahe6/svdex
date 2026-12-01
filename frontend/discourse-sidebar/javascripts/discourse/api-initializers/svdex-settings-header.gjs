import Component from "@glimmer/component";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import { apiInitializer } from "discourse/lib/api";
import dIcon from "discourse/ui-kit/helpers/d-icon";

class SettingsHeaderIcon extends Component {
  @service currentUser;

  <template>
    {{#if this.currentUser}}
      <li class="header-dropdown-toggle svdex-settings-header-icon">
        <LinkTo class="btn icon btn-flat no-text" @route="preferences" @model={{this.currentUser}}
          aria-label="Settings" title="Settings">
          {{dIcon "gear"}}
        </LinkTo>
      </li>
    {{/if}}
  </template>
}

export default apiInitializer(api => {
  api.headerIcons.add("svdex-settings", SettingsHeaderIcon, { after: "search", before: "hamburger" });
});
