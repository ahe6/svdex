import Component from "@glimmer/component";
import { concat } from "@ember/helper";
import { and } from "truth-helpers";
import DMenu from "discourse/float-kit/components/d-menu";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import truncatedTooltip from "../lib/svdex-truncated-tooltip";

const triggers = { desktop: ["hover", "click"], mobile: ["click"] };
const untriggers = { desktop: ["hover", "click"], mobile: ["click"] };

export default class DirectoryReferencePreview extends Component {
  get preview() { return this.args.entries?.slice(0, 2) || []; }
  get moreCount() { return Math.max(0, (this.args.entries?.length || 0) - 2); }

  <template>
    {{#if this.preview.length}}
      <span class="svdex-reference-preview">
        {{#each this.preview as |entry index|}}
          <span class="svdex-reference-line">
            <span class="svdex-reference-name" {{truncatedTooltip entry.name}}>
              {{#if entry.url}}<a href={{entry.url}}>{{entry.name}}</a>{{else}}{{entry.name}}{{/if}}
            </span>
            {{#if (and index this.moreCount)}}
              <DMenu class="btn-flat svdex-reference-more"
                @label={{concat "+" this.moreCount}} @ariaLabel={{@menuLabel}}
                @triggers={{triggers}} @untriggers={{untriggers}} @hoverGracePeriod={{250}} @offset={{4}}>
                <DDropdownMenu class="svdex-reference-menu" aria-label={{@label}} as |dropdown|>
                  {{#each @entries as |reference|}}
                    <dropdown.item>
                      {{#if reference.url}}
                        <a class="btn btn-flat" href={{reference.url}}>
                          <span>{{reference.name}}{{#if reference.role}} <span class="svdex-organization-reference__role">({{reference.role}})</span>{{/if}}</span>
                        </a>
                      {{else}}
                        <span class="svdex-reference-menu__text">
                          <span>{{reference.name}}{{#if reference.role}} <span class="svdex-organization-reference__role">({{reference.role}})</span>{{/if}}</span>
                        </span>
                      {{/if}}
                    </dropdown.item>
                  {{/each}}
                </DDropdownMenu>
              </DMenu>
            {{/if}}
          </span>
        {{/each}}
      </span>
    {{else}}—{{/if}}
  </template>
}
