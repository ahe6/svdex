import { concat, fn } from "@ember/helper";
import DButton from "discourse/ui-kit/d-button";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { formatUsdAmount, formatUsdCents } from "../lib/svdex-financial-format";
import RestrictedDealLink from "./svdex-restricted-deal-link.gjs";

export const BID_BOARD = {
  key: "buy", heading: "Bids", button: "Post bid", anchor: "bids",
  empty: "No open bids.", tableLabel: "Buying interest",
};

export const ASK_BOARD = {
  key: "sell", heading: "Asks", button: "Post ask", anchor: "asks",
  empty: "No open asks.", tableLabel: "Selling interest",
};

function marketAmount(minimum, maximum, compact = false) {
  const format = cents => compact ? formatUsdAmount(cents, { cents: true }) : formatUsdCents(cents);
  if (!maximum) return format(minimum);
  return `${format(minimum)}${compact ? "–" : " to "}${format(maximum)}`;
}

export default <template>
  <section class="svdex-market-board" id={{@side.anchor}} aria-label={{@side.heading}}>
    <header>
      <div>
        <h2>{{@side.heading}}</h2>
        {{#if @total}}
          <span class="svdex-security-interest-total">{{if @minimum "At least "}}{{formatUsdCents @total}} {{if @publicOnly "publicly shared" "shared"}}</span>
        {{/if}}
      </div>
      {{yield}}
    </header>
    {{#if @rows.length}}
      {{#if @note}}<p class="svdex-public-interest-note">{{@note}}</p>{{/if}}
      <table class="svdex-secondary-table svdex-company-interest-table" aria-label={{@side.tableLabel}}>
        <thead><tr><th scope="col">Security</th><th scope="col">Amount</th></tr></thead>
        {{#each @rows as |row|}}
          <tbody class="svdex-market-entry">
            <tr class={{if row.restricted "svdex-market-restricted"}}>
              <td>
                {{#if row.restricted}}
                  <RestrictedDealLink @label="Request access to this ask" />
                {{else}}
                  {{#if row.url}}
                    <a class="svdex-market-title" href={{row.url}}>{{or row.security row.title}}</a>
                  {{else}}
                    <span class="svdex-market-title">{{or row.security row.title}}</span>
                  {{/if}}
                {{/if}}
              </td>
              {{#if row.restricted}}
                <td class="svdex-market-amount" aria-label="Amount restricted"><span class="svdex-market-amount-placeholder" aria-hidden="true"></span></td>
              {{else}}
                <td class="svdex-market-amount">
                  <span title={{marketAmount row.amount_cents row.max_amount_cents}}>{{marketAmount row.amount_cents row.max_amount_cents true}}</span>
                </td>
              {{/if}}
            </tr>
            {{#if (and (not row.restricted) (or row.username row.exemption row.instrument row.mine row.created_at (and row.owned @onWithdraw)))}}
              <tr class="svdex-market-details-row">
                <td>
                  <div class="svdex-market-meta">
                    {{#if row.username}}<a class="svdex-market-poster" href="/u/{{row.username}}" title={{or row.poster_name row.username}}>{{or row.poster_name row.username}}</a>{{/if}}
                    {{#if row.verified_tier_usd}}
                      <span class="svdex-market-verified" title={{if (eq @side.key "buy") "Verified buying capacity" "Verified holdings for this company"}}>
                        {{dIcon "shield-halved"}}<span>{{formatUsdAmount row.verified_tier_usd}}+</span>
                        <span class="sr-only">{{if (eq @side.key "buy") "in verified buying capacity" "in verified holdings for this company"}}</span>
                      </span>
                    {{/if}}
                    {{#if row.exemption}}<span class="svdex-market-exemption">{{row.exemption}}</span>{{/if}}
                    {{#if row.instrument}}<span>{{row.instrument}}</span>{{/if}}
                    {{#if row.mine}}<span>Your indication</span>{{/if}}
                  </div>
                </td>
                <td>
                  <div class="svdex-market-meta svdex-market-row-actions">
                    {{#if row.created_at}}<time datetime={{row.created_at}}>{{dAgeWithTooltip row.created_at}}</time>{{/if}}
                    {{#if (and row.owned @onWithdraw)}}
                      <DButton class="btn-link" @translatedLabel="Close" @translatedAriaLabel={{concat "Close " row.title}} @action={{fn @onWithdraw row}} />
                    {{/if}}
                  </div>
                </td>
              </tr>
            {{/if}}
          </tbody>
        {{/each}}
      </table>
      {{#if @aggregateOnly}}<p class="svdex-public-interest-note">Some public interest is shared as a total only.</p>{{/if}}
    {{else if (not @pending)}}
      <p class="svdex-section-empty {{if @note "svdex-market-board-empty-with-note"}}">
        <span>{{if @aggregateOnly "Public interest is available as a total." @side.empty}}</span>
        {{#if @note}}<span>{{@note}}</span>{{/if}}
      </p>
    {{/if}}
  </section>
</template>;
