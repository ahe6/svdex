import Component from "@glimmer/component";
import { trustHTML } from "@ember/template";
import { avatarImg } from "discourse/lib/avatar-utils";
import truncatedTooltip from "../lib/svdex-truncated-tooltip";
import OrganizationReferences from "./svdex-organization-references.gjs";
export function profileLogo(profile) { return trustHTML(avatarImg({ size: "large", avatarTemplate: profile.logo_template, alt: "", title: profile.name })); }

export const ProfileHeading = <template>
  <div class="svdex-profile-heading">
    {{#if @profile.logo_template}}
      <div class="svdex-profile-logo">{{profileLogo @profile}}</div>
    {{/if}}
    <div class="svdex-profile-heading__text">
      <h1>{{or @title @profile.name}}</h1>
      {{#if @byline}}<p class="svdex-profile-byline">{{@byline}}</p>{{/if}}
      {{#if @keyPeople.length}}
        <div class="svdex-profile-key-people" id="svdex-company-key-people">
          <span class="svdex-profile-key-people-label">Key people:</span>
          <span class="svdex-profile-key-people-names">
            <OrganizationReferences @entries={{@keyPeople}} @showRoles={{false}} @commaSeparated={{true}} />
          </span>
        </div>
      {{/if}}
    </div>
    {{#if (has-block "actions")}}<div class="svdex-independent-company-actions">{{yield to="actions"}}</div>{{/if}}
  </div>
</template>;

export default class ProfileIdentity extends Component {
  <template>
    <div class="user-info small svdex-person-named">
      <div class="user-image">
        <div class="user-image-inner"><a aria-hidden="true" tabindex="-1" href={{@profile.url}}>{{profileLogo @profile}}</a></div>
      </div>
      <div class="user-detail">
        <div class="name-line">
          <span class="name-wrapper" role="heading" aria-level="3" {{truncatedTooltip @profile.name}}>
            <a href={{@profile.url}}><span class="name">{{@profile.name}}</span></a>
          </span>
          <span class="svdex-company-summary" {{truncatedTooltip @profile.summary}}>{{@profile.summary}}</span>
        </div>
        <div class="title"></div>
      </div>
    </div>
  </template>
}
