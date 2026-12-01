import { eq } from "truth-helpers";
import { formatUsdCents } from "../lib/svdex-financial-format";
import { interestInstrumentName } from "../lib/svdex-interest-instruments";

function entries(details, side) {
  return details.filter(row => row.side === side && !row.private_entry);
}

export default <template>
  {{#let (eq @side "buy") (entries @board.details @side) (if (eq @side "buy") "Buying interest" "Selling interest") as |buy rows heading|}}
    <section id={{if buy "bids" "asks"}} class="svdex-security-interest-side" aria-label={{heading}}>
      <div class="svdex-security-interest-side-header">
        <div>
          <h2>{{heading}}</h2>
          {{#let (if buy @board.buy_cents @board.sell_cents) as |total|}}
            {{#if total}}<span class="svdex-security-interest-total">{{formatUsdCents total}} total</span>{{/if}}
          {{/let}}
        </div>
        {{yield}}
      </div>
      {{#if rows.length}}
        <table class="svdex-secondary-table" aria-label={{if buy "Buy indications" "Sell indications"}}>
          <thead><tr><th scope="col">Security class</th><th scope="col">Amount</th></tr></thead>
          <tbody>
            {{#each rows as |row|}}
              <tr>
                <td>
                  {{if row.security_class row.security_class "Any eligible class"}}
                  {{#if (interestInstrumentName row.instrument_type)}}
                    <span class="svdex-secondary-class">{{interestInstrumentName row.instrument_type}}</span>
                  {{/if}}
                  {{#if row.mine}}
                    <span class="svdex-secondary-class">Your indication</span>
                  {{/if}}
                </td>
                <td>{{formatUsdCents row.amount_cents}}</td>
              </tr>
            {{/each}}
          </tbody>
        </table>
      {{else}}
        <p class="svdex-section-empty">{{if buy "No buying interest posted yet." "No selling interest posted yet."}}</p>
      {{/if}}
    </section>
  {{/let}}
</template>
