import Component from "@glimmer/component";
import { action } from "@ember/object";
import { fn, hash } from "@ember/helper";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import DLoadMore from "discourse/ui-kit/d-load-more";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { dealFilterCount, dealFilters } from "../lib/svdex-deal-filters";
import { INSTRUMENTS, inferredInstrument } from "../lib/svdex-offering-instruments";
import { offeringDisplayTitle, offeringExemption, offeringTableTerms } from "../lib/svdex-offering-terms";
import truncatedTooltip from "../lib/svdex-truncated-tooltip";
import RestrictedDealLink from "./svdex-restricted-deal-link.gjs";

export default class SecuritiesDirectory extends Component {
  @service site;
  @service router;
  @service svdexBrowseReturn;
  @tracked previews = [];
  @tracked restoringScroll = false;

  get rows() {
    const rows = (this.args.topics ?? this.args.list?.topics ?? []).map(topic => ({
      id: `offering-${topic.id}`,
      title: offeringDisplayTitle(topic.title),
      summary: topic.svdex_listing?.summary,
      logo: topic.svdex_organization_logo,
      instrument: INSTRUMENTS.find(type => type.id === inferredInstrument(topic.svdex_listing, topic.title))?.name,
      terms: offeringTableTerms(topic.svdex_listing),
      exemption: offeringExemption(topic),
    }));
    if (this.args.scoped) return rows;
    const url = this.router.currentURL ?? "";
    const params = new URLSearchParams(url.split("?")[1]);
    const { exemption, ...filters } = dealFilters(url, this.args.context);
    if (exemption === "506c" || dealFilterCount(filters) || params.get("svdex_company") || params.get("search")) return rows;
    return rows.concat(this.previews);
  }

  @action async loadPreviews() {
    if (this.args.scoped || !this.site.svdex_private_access_available || this.site.svdex_private_offerings_category_id) return;
    try {
      const { offerings } = await ajax("/listings/previews.json");
      if (!this.isDestroying) this.previews = offerings.map((preview, index) => ({
        id: `restricted-${index}`,
        restricted: true,
        instrument: INSTRUMENTS.find(type => type.id === preview.instrument_type)?.name,
        terms: offeringTableTerms(preview),
        exemption: preview.exemption,
      }));
    } catch (error) {
      if (!this.isDestroying) popupAjaxError(error);
    }
  }

  @action async loadMore() {
    const list = this.args.list;
    try {
      await list.loadMore();
    } catch (error) {
      list.set("loadingMore", false);
      popupAjaxError(error);
    }
  }

  @action async restoreScroll(element) {
    if (!this.args.list) return;
    const source = this.svdexBrowseReturn.returning?.offeringList;
    if (!source || source.scoped !== Boolean(this.args.scoped)) return;
    const list = this.args.list;
    this.restoringScroll = true;
    let count = list?.topics.length || 0;
    while (count < source.count && list?.more_topics_url && !this.isDestroying) {
      await this.loadMore();
      if (list.topics.length <= count) break;
      count = list.topics.length;
    }
    requestAnimationFrame(() => {
      if (this.isDestroying || !element.isConnected) return;
      window.scrollTo(0, source.top);
      element.scrollLeft = source.left;
      this.restoringScroll = false;
    });
  }

  <template>
    <section class="svdex-securities-directory" aria-label="Offerings" {{didInsert this.loadPreviews}}>
      <DLoadMore @enabled={{and @list.more_topics_url (not this.restoringScroll)}} @isLoading={{@list.loadingMore}} @action={{this.loadMore}}>
        <div class="svdex-offerings-scroll" {{didInsert this.restoreScroll}}>
          <table class="svdex-secondary-table svdex-securities-list-table svdex-offerings-table">
            <thead>
              <tr>
                <th scope="col">Offering</th>
                <th scope="col" class="svdex-securities-wide-field svdex-offering-instrument">Instrument</th>
                <th scope="col" class="svdex-offering-terms-column">Terms</th>
                <th scope="col" class="svdex-securities-wide-field svdex-offering-target">Target</th>
                <th scope="col" class="svdex-securities-wide-field svdex-offering-amount">Minimum</th>
                <th scope="col" class="svdex-securities-wide-field svdex-offering-exemption">Exemption</th>
              </tr>
            </thead>
            <tbody>
              {{#each this.rows key="id" as |row|}}
                <tr>
                  <th scope="row">
                    {{#if row.restricted}}
                      <RestrictedDealLink @label="Request access to this offering" />
                    {{else}}
                      <div class="svdex-offering-identity">
                        <span class="svdex-offering-issuer-mark" aria-hidden="true">
                          {{#if row.logo}}
                            <img class="avatar svdex-offering-issuer-logo" src={{row.logo}} width="32" height="32" alt="" loading="lazy" />
                          {{else}}
                            {{dIcon "file-lines"}}
                          {{/if}}
                        </span>
                        <div class="svdex-offering-identity-text">
                          <LinkTo @route="securities-interest" @model={{row.id}} @query={{hash view="offerings"}} class="svdex-offering-name"
                            {{truncatedTooltip row.title}}
                            {{on "click" (fn this.svdexBrowseReturn.rememberOffering @list @scoped) capture=true}}>{{row.title}}</LinkTo>
                          {{#if row.summary}}<span class="svdex-secondary-class svdex-security-preview" {{truncatedTooltip row.summary}}>{{row.summary}}</span>{{/if}}
                          {{#if row.exemption}}<span class="svdex-secondary-class svdex-offering-inline-exemption">{{row.exemption}}</span>{{/if}}
                        </div>
                      </div>
                    {{/if}}
                  </th>
                  <td class="svdex-securities-wide-field svdex-offering-instrument">{{or row.instrument "—"}}</td>
                  <td>
                    {{row.terms.primary}}
                    {{#if row.terms.secondary}}<span class="svdex-secondary-class">{{row.terms.secondary}}</span>{{/if}}
                    {{#if row.instrument}}<span class="svdex-secondary-class svdex-securities-compact-field">{{row.instrument}}</span>{{/if}}
                    {{#if row.terms.compactAmounts}}<span class="svdex-secondary-class svdex-securities-compact-field">{{row.terms.compactAmounts}}</span>{{/if}}
                  </td>
                  <td class="svdex-securities-wide-field svdex-offering-target" aria-label={{row.terms.targetLabel}}>
                    <span title={{row.terms.targetLabel}}>{{or row.terms.target "—"}}</span>
                  </td>
                  <td class="svdex-securities-wide-field">{{or row.terms.minimum "—"}}</td>
                  <td class="svdex-securities-wide-field svdex-offering-exemption">{{or row.exemption "—"}}</td>
                </tr>
              {{else}}
                <tr><td colspan="6" class="svdex-section-empty">{{if @scoped "No offerings yet." "No offerings match these filters."}}</td></tr>
              {{/each}}
            </tbody>
          </table>
        </div>
      </DLoadMore>
    </section>
  </template>
}
