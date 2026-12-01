import Component from "@glimmer/component";
import { service } from "@ember/service";
import { concat } from "@ember/helper";
import { trustHTML } from "@ember/template";
import DButton from "discourse/ui-kit/d-button";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import SecurityInterestSide from "../components/svdex-security-interest-side.gjs";
import MarketBoardSide, { BID_BOARD } from "../components/svdex-market-board-side.gjs";
import { ProfileActivity } from "../components/svdex-company-profile-summary.gjs";
import { ProfileHeading } from "../components/svdex-profile-identity.gjs";
import ListingContact from "../components/svdex-listing-contact.gjs";
import InterestTopicButton from "../components/svdex-interest-topic-button.gjs";
import { offeringDisplayTitle } from "../lib/svdex-offering-terms";
import { homeOfferFigures, listingFigures } from "../lib/svdex-home-offer-figures";
import { INSTRUMENTS, inferredInstrument } from "../lib/svdex-offering-instruments";
import { interestInstrumentName } from "../lib/svdex-interest-instruments";
import OfferingWorkspaceNav from "../components/svdex-offering-workspace-nav.gjs";
import IssuerPeople from "../components/svdex-issuer-people.gjs";
import IssuerUpdates from "../components/svdex-issuer-updates.gjs";

const bidBoard = { ...BID_BOARD, heading: "Public bids" };

export default class SecuritiesInterest extends Component {
  @service siteSettings;

  get facts() {
    const { issuer_profile: issuer, listing, name } = this.args.model;
    const instrument = inferredInstrument(listing, name);
    const target = listingFigures(listing).find(fact => fact.key === "offering_size");
    const [, ...terms] = homeOfferFigures(listing);
    return [
      { label: "Stage", value: issuer?.stage },
      { label: "Instrument", value: INSTRUMENTS.find(item => item.id === instrument)?.name },
      ...[...terms, target].filter(Boolean).map(fact => ({
        label: fact.key === "valuation" ? "Post-money" : fact.label,
        title: fact.key === "valuation" ? "Post-money valuation" : undefined,
        value: fact.value.replace(/^USD\s+/, "$"),
      })),
    ].filter(fact => fact.value && fact.value !== "—");
  }
  get offeringBids() {
    return this.args.model.details.filter(row => row.side === "buy" && !row.private_entry).map(row => ({
      security: row.security_class || "Any eligible class",
      instrument: interestInstrumentName(row.instrument_type),
      amount_cents: row.amount_cents,
      mine: row.mine,
    }));
  }
  get postBidUnavailableReason() {
    if (this.args.model.closed) return "This offering is closed.";
    return "Public bids are unavailable for this offering.";
  }
  get summary() { return this.args.model.listing?.summary || this.args.model.summary; }
  get paragraphs() {
    const issuer = this.args.model.issuer_profile;
    return (this.summary?.trim() || issuer?.description || issuer?.summary || "")
      .split(/\r?\n\s*\r?\n/).map(paragraph => paragraph.trim()).filter(Boolean);
  }
  get additionalInformation() { return trustHTML(this.args.model.additional_information || ""); }
  get title() {
    const { offering, name } = this.args.model;
    return offering ? offeringDisplayTitle(name) : name;
  }

  <template>
    <section class="container {{unless @model.offering 'svdex-section'}} svdex-securities-detail">
      {{#if @model.offering}}
        <OfferingWorkspaceNav @offering={{@model}} />
        {{#if (eq @controller.view "updates")}}
          <IssuerUpdates @list={{@model.updatesList}} />
        {{else if (and (eq @controller.view "people") @model.issuer_profile.id)}}
          <IssuerPeople @organizationId={{@model.issuer_profile.id}} />
        {{else}}
          <div class="user-main user-summary-page svdex-offering-profile">
            <header class="svdex-independent-company-header">
              <ProfileHeading @profile={{@model.issuer_profile}} @title={{this.title}} @keyPeople={{@model.issuer_profile.key_people}} />
              <ListingContact @listingPath={{concat "/securities/interest/" @model.id}} @username={{@model.contact_chat_username}} />
            </header>
            <div class="user-content">
              <div class="svdex-company-profile-summary svdex-company-market-profile">
                <div class="svdex-market-overview svdex-offering-overview">
                  {{#if (or this.paragraphs.length @model.closed)}}
                    <div class="svdex-profile-description">
                      {{#each this.paragraphs as |paragraph|}}<p>{{paragraph}}</p>{{/each}}
                      {{#if @model.closed}}<p>Offering closed</p>{{/if}}
                    </div>
                  {{/if}}
                  {{#if this.facts.length}}
                    <section class="svdex-organization-details" aria-label="Offering terms">
                      <dl class="svdex-organization-facts">
                        {{#each this.facts as |fact|}}<div><dt title={{fact.title}}>{{fact.label}}</dt><dd>{{fact.value}}</dd></div>{{/each}}
                      </dl>
                    </section>
                  {{/if}}
                  <div class="svdex-company-profile-activity">
                    <ProfileActivity @topics={{@model.updates}} @url="?view=updates" />
                  </div>
                </div>
              </div>
              <div class="svdex-company-market svdex-offering-buy-board">
                <MarketBoardSide @side={{bidBoard}} @rows={{this.offeringBids}} @total={{@model.buy_cents}}
                  @publicOnly={{true}} @aggregateOnly={{@model.buy_aggregate_only}}>
                  {{#if this.siteSettings.svdex_interest_enabled}}
                    {{#if @model.allow_public_interest}}
                      <InterestTopicButton @subject={{@model.name}} @side="buy" @label={{bidBoard.button}} @icon="plus" class="btn-flat svdex-market-post" />
                    {{else}}
                      <DButton class="btn-flat svdex-market-post" @icon="plus" @translatedLabel={{bidBoard.button}}
                        @translatedTitle={{this.postBidUnavailableReason}} @disabled={{true}} />
                    {{/if}}
                  {{/if}}
                </MarketBoardSide>
                {{#if @model.additional_information}}
                  <section class="svdex-offering-information" aria-labelledby="svdex-offering-information-title">
                    <h2 id="svdex-offering-information-title">Additional information</h2>
                    <div class="svdex-offering-information-copy">{{this.additionalInformation}}</div>
                  </section>
                {{/if}}
              </div>
            </div>
          </div>
        {{/if}}
      {{else}}
        <a class="svdex-security-back" href="/companies">{{dIcon "arrow-left"}} Back to Companies</a>
        <header class="svdex-security-detail-header">
          <div class="svdex-security-title-row"><h1>{{this.title}}</h1></div>
          {{#if this.summary}}<p>{{this.summary}}</p>{{/if}}
          {{#if @model.security_class}}<p>{{@model.security_class}}</p>{{/if}}
          {{#if @model.profile_url}}
            <a class="svdex-security-profile-link" href={{@model.profile_url}}>View profile</a>
          {{/if}}
        </header>
        <div class="svdex-security-interest-sides">
          <SecurityInterestSide @side="buy" @board={{@model}} />
          <SecurityInterestSide @side="sell" @board={{@model}} />
        </div>
        {{#if @model.aggregate_only}}<p class="svdex-secondary-note">Some indications are shared in aggregate only.</p>{{/if}}
      {{/if}}
    </section>
  </template>
}
