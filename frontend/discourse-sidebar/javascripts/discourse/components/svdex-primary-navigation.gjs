import Component from "@glimmer/component";
import { getOwner } from "@ember/owner";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import BaseCommunitySectionLink from "discourse/lib/sidebar/base-community-section-link";
import primaryLinks from "../lib/svdex-primary-links.gjs";

export default class SvdexPrimaryNavigation extends Component {
  @service header;
  @service site;
  @service siteSettings;

  links = primaryLinks(this.siteSettings, { header: true }).map(factory => {
    const Link = factory(BaseCommunitySectionLink);
    return new Link(getOwner(this));
  });

  <template>
    {{#if this.site.desktopView}}
      {{#unless this.header.topicInfoVisible}}
        <nav class="svdex-primary-navigation" aria-label="Primary navigation">
          <ul class="svdex-primary-nav-list">
            {{#each this.links as |link|}}
              {{#if link.shouldDisplay}}
                <li data-list-item-name={{link.name}}>
                  {{#if link.href}}
                    <a
                      href={{link.href}}
                      class={{if link.currentWhen "active"}}
                      aria-current={{if link.currentWhen "page"}}
                    >{{link.text}}</a>
                  {{else}}
                    <LinkTo
                      @route={{link.route}}
                      @query={{link.query}}
                      @current-when={{link.currentWhen}}
                      aria-current={{if link.currentWhen "page"}}
                    >{{link.text}}</LinkTo>
                  {{/if}}
                </li>
              {{/if}}
            {{/each}}
          </ul>
        </nav>
      {{/unless}}
    {{/if}}
  </template>
}
