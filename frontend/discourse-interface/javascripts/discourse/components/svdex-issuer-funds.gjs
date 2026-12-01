import Component from "@glimmer/component";
import { action } from "@ember/object";
import { tracked } from "@glimmer/tracking";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import DLoadMore from "discourse/ui-kit/d-load-more";
import CompaniesTable from "./svdex-companies-table.gjs";

const fundTable = { isFund: true, kind: "funds", screener: true, identityKey: "svdex.company.fund" };

export default class IssuerFunds extends Component {
  @tracked funds = [];
  @tracked hasMore = false;
  @tracked loading = false;
  @tracked failed = false;
  page = 0;
  request = 0;
  fundTable = fundTable;

  @action reset() {
    this.page = 0;
    this.funds = [];
    this.hasMore = false;
    return this.load();
  }

  @action async load() {
    const request = ++this.request;
    this.loading = true;
    this.failed = false;
    try {
      const data = await ajax("/fund-profiles.json", { data: {
        svdex_manager: this.args.organizationId,
        svdex_screener: "1",
        order: "svdex_aum",
        page: this.page,
      } });
      if (this.isDestroying || request !== this.request) return;
      this.funds = [...this.funds, ...data.profiles];
      this.hasMore = data.has_more;
      this.page++;
    } catch {
      if (!this.isDestroying && request === this.request) this.failed = true;
    } finally {
      if (!this.isDestroying && request === this.request) this.loading = false;
    }
  }

  <template>
    <section class="svdex-section users-directory directory" aria-label="Managed funds" {{didInsert this.reset}} {{didUpdate this.reset @organizationId}}>
      <DLoadMore @action={{this.load}} @enabled={{and this.hasMore (not this.failed)}} @isLoading={{this.loading}}>
        {{#if this.funds.length}}<CompaniesTable @controller={{this.fundTable}} @items={{this.funds}} @sortable={{false}} />{{/if}}
      </DLoadMore>
      {{#if this.failed}}
        <p role="alert">Funds couldn’t be loaded.</p>
        <DButton @translatedLabel="Try again" @action={{this.load}} />
      {{else if this.loading}}
        <p role="status">Loading funds…</p>
      {{else if (not this.funds.length)}}
        <p class="svdex-section-empty">No listed funds.</p>
      {{/if}}
    </section>
  </template>
}
