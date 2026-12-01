import DiscoveriesSummary from "./svdex-discoveries-summary.gjs";
import CompanyMarketBoard from "./svdex-company-market-board.gjs";
import Component from "@glimmer/component";
import FollowEntity from "./svdex-follow-entity.gjs";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";
import DButton from "discourse/ui-kit/d-button";
import DConditionalLoadingSpinner from "discourse/ui-kit/d-conditional-loading-spinner";
import dAgeWithTooltip from "discourse/ui-kit/helpers/d-age-with-tooltip";
import OrganizationReferences from "./svdex-organization-references.gjs";
import { offeringDetailUrl } from "../lib/svdex-securities-urls";
import { directoryFacts } from "../lib/svdex-directory-columns";

export const ProfileTopics = <template>
  <ul class="svdex-profile-topic-links">
    {{#each @topics key="id" as |topic|}}
      <li>
        <a href={{if @offerings (offeringDetailUrl topic.id) topic.url}}>{{topic.title}}</a>
        <time datetime={{topic.created_at}}>{{dAgeWithTooltip topic.created_at}}</time>
      </li>
    {{/each}}
  </ul>
</template>;

export const ProfileActivity = <template>
  <section class={{if @offerings "svdex-company-profile-offerings" "svdex-company-profile-updates"}}>
    <div class="svdex-company-profile-section-heading">
      <h2 class="stats-title">{{if @offerings "Offerings" "Updates"}}</h2>
      {{#if (and @topics.length @url)}}
        <a class="more" href={{@url}} aria-label={{if @offerings "View all offerings" "View all updates"}}>View all</a>
      {{/if}}
    </div>
    {{#if @topics.length}}
      <ProfileTopics @topics={{@topics}} @offerings={{@offerings}} />
    {{else}}
      <p class="svdex-section-empty">{{if @offerings "No offerings yet." "No updates yet."}}</p>
    {{/if}}
  </section>
</template>;

const Description = <template>
  <div class="svdex-profile-description">{{#each @paragraphs as |paragraph|}}<p>{{paragraph}}</p>{{/each}}</div>
</template>;

export default class CompanyProfileSummary extends Component {
  @tracked data;
  @tracked loading = true;
  @tracked failed = false;
  request = 0;
  get profile() { return this.args.data || this.data; }
  get pending() { return this.args.data ? false : this.loading; }
  @action async load() {
    if (this.args.data) return;
    const request = ++this.request;
    this.loading = true;
    this.failed = false;
    this.data = null;
    try {
      const data = await ajax(`/listings/company-profile/${encodeURIComponent(this.args.user.username)}.json`);
      if (!this.isDestroying && request === this.request) this.data = data;
    } catch {
      if (!this.isDestroying && request === this.request) this.failed = true;
    } finally {
      if (!this.isDestroying && request === this.request) this.loading = false;
    }
  }
  get facts() {
    const c = this.profile?.company;
    if (!c) return [];
    const keys = {people:"key_people", buy_interest:"buy_interest", sell_interest:"sell_interest", sector:"sector", valuation:"last_valuation", funding:"total_funding", location:"location", strategy:"strategy_focus", aum:"aum", fund_life:"fund_life", open:"open_offerings"};
    const facts = directoryFacts(c, c.kind, !this.isFund).map(fact => ({
      ...fact,
      label: `svdex.company.${keys[fact.key]}`,
      value: fact.people ? c.key_people?.length || "—" : fact.value,
      url: fact.people ? (c.key_people?.length ? "#svdex-company-key-people" : null) : fact.url,
    }));
    const order = this.isFund ? ["strategy", "aum", "people", "fund_life", "location", "open"] : ["sector", "valuation", "people", "funding", "location", "buy_interest", "open", "sell_interest"];
    return facts.filter(fact => this.isFund ||
      (!["buy_interest", "sell_interest", "people", "open"].includes(fact.key) && fact.value && fact.value !== "—")
    ).sort((a, b) => order.indexOf(a.key) - order.indexOf(b.key));
  }
  get isFund() { return this.profile?.company.kind === "funds"; }
  get relatedEntities() {
    const company = this.profile.company;
    return (company.related_entities || []).filter(entry => !(company.fund_managers?.length && entry.role === "Manager"));
  }
  get marketTarget() {
    if (this.args.data?.profile?.listed === false) return;
    if (this.args.data?.profile?.id) return `profile-${this.args.data.profile.id}`;
    if (this.args.user?.id) return `account-${this.args.user.id}`;
  }
  get showCompanyLayout() { return this.marketTarget && !this.isFund; }
  get updates() { return this.showCompanyLayout && this.profile.updates_url ? this.profile.updates.slice(0, 2) : this.profile.updates; }
  get offerings() { return this.isFund ? this.profile.offerings : this.profile.offerings.slice(0, 1); }
  get companyWorkspace() { return this.args.data?.profile?.kind === "companies"; }
  get moreOfferingsUrl() {
    if (this.isFund || this.profile.offerings.length > 1) {
      return this.companyWorkspace ? "?view=offerings" : this.profile.company.offerings_url;
    }
  }
  get heading() { return this.isFund ? "Fund details" : "Company details"; }
  get isSpv() { return this.profile?.company.entity_type === "spv"; }
  get stage() { return this.isFund ? null : this.profile?.company.stage; }

  <template>
    <div class="svdex-company-profile-summary {{if this.showCompanyLayout "svdex-company-market-profile"}}" {{didInsert this.load}} {{didUpdate this.load @user.id}}>
      <DConditionalLoadingSpinner @condition={{this.pending}}>
        {{#if this.failed}}
          <p class="alert alert-error">Company details could not be loaded.</p>
          <DButton @translatedLabel="Try again" @action={{this.load}} />
        {{else if this.profile}}
          {{#unless @data}}<FollowEntity @tagUrl={{this.profile.company.company_tag.url}} />{{/unless}}
          {{#if (and (not this.showCompanyLayout) @paragraphs.length)}}<Description @paragraphs={{@paragraphs}} />{{/if}}
          <div class={{if this.showCompanyLayout "svdex-market-overview" "svdex-profile-section-grid"}}>
            {{#if (and this.showCompanyLayout @paragraphs.length)}}<Description @paragraphs={{@paragraphs}} />{{/if}}
            <section class="svdex-organization-details" aria-label={{this.heading}}>
              {{#unless this.showCompanyLayout}}<h2 class="stats-title">{{this.heading}}{{#if this.isSpv}} · SPV{{/if}}</h2>{{/unless}}
              <dl class="svdex-organization-facts">
                {{#each this.facts as |fact|}}<div><dt>{{i18n fact.label}}</dt><dd>{{#if fact.url}}<a href={{fact.url}}>{{fact.value}}</a>{{else}}{{fact.value}}{{/if}}</dd></div>{{/each}}
                {{#if this.stage}}<div><dt>Stage</dt><dd>{{this.stage}}</dd></div>{{/if}}
                {{#if this.profile.company.fund_managers.length}}
                  <div><dt>Manager</dt><dd>
                    {{#each this.profile.company.fund_managers as |manager index|}}{{~#if index}}, {{/if}}<a href={{manager.url}}>{{manager.name}}</a>{{/each}}
                  </dd></div>
                {{else if this.profile.company.manager_name}}
                  <div><dt>Manager</dt><dd>{{#if this.profile.company.manager_url}}<a href={{this.profile.company.manager_url}}>{{this.profile.company.manager_name}}</a>{{else}}{{this.profile.company.manager_name}}{{/if}}</dd></div>
                {{/if}}
                {{#if (and this.isFund this.profile.company.svdex_affiliated)}}<div><dt>Affiliation</dt><dd>SVDEX</dd></div>{{/if}}
                {{#if this.profile.company.fund_domicile}}<div><dt>Fund domicile</dt><dd>{{this.profile.company.fund_domicile}}</dd></div>{{/if}}
              </dl>
              {{#if (and (not @keyPeopleInHeader) this.profile.company.key_people.length)}}
                <section class="svdex-company-profile-references" id="svdex-company-key-people">
                  <h3 class="stats-title">Key people</h3>
                  <OrganizationReferences @entries={{this.profile.company.key_people}} @showRoles={{false}} />
                </section>
              {{/if}}
              {{#unless @data}}
                {{#if this.profile.company.managed_funds_url}}<a href={{this.profile.company.managed_funds_url}}>Managed funds</a>{{/if}}
              {{/unless}}
              {{#if this.relatedEntities.length}}
                <section class="svdex-company-profile-references">
                  <h3 class="stats-title">Related entities</h3>
                  <OrganizationReferences @entries={{this.relatedEntities}} @showRoles={{false}} />
                </section>
              {{/if}}
              {{#if this.profile.company.facts_as_of}}<p class="svdex-company-facts-source">Facts as of {{this.profile.company.facts_as_of}}{{#if this.profile.company.source_url}} · <a href={{this.profile.company.source_url}}>Source</a>{{/if}}</p>
              {{else if this.profile.company.source_url}}<p class="svdex-company-facts-source"><a href={{this.profile.company.source_url}}>Source</a></p>{{/if}}
            </section>
            <div class="svdex-company-profile-activity">
              <ProfileActivity @topics={{this.updates}} @url={{if this.companyWorkspace "?view=updates" this.profile.updates_url}} />
              <ProfileActivity @topics={{this.offerings}} @url={{this.moreOfferingsUrl}} @offerings={{true}} />
            </div>
          </div>
          {{#if this.marketTarget}}
            <CompanyMarketBoard @target={{this.marketTarget}} @name={{or @data.profile.name @user.name @user.username}} @fund={{this.isFund}} />
          {{/if}}
          <DiscoveriesSummary @user={{@user}} @credit={{@data.discovery}} @attributionOnly={{true}} />
        {{/if}}
      </DConditionalLoadingSpinner>
    </div>
  </template>
}
