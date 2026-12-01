import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import DLoadMore from "discourse/ui-kit/d-load-more";
import PeopleTable from "./svdex-people-table.gjs";

export default class IssuerPeople extends Component {
  @tracked people = [];
  @tracked hasMore = false;
  @tracked loading = false;
  @tracked failed = false;
  page = 0;
  request = 0;

  @action reset() {
    this.page = 0;
    this.people = [];
    this.hasMore = false;
    return this.load();
  }

  @action async load() {
    const request = ++this.request;
    this.loading = true;
    this.failed = false;
    try {
      const data = await ajax("/company-profiles.json", { data: {
        kind: "people", svdex_organization: this.args.organizationId, asc: true, page: this.page,
      } });
      if (this.isDestroying || request !== this.request) return;
      this.people = [...this.people, ...data.profiles];
      this.hasMore = data.has_more;
      this.page++;
    } catch {
      if (!this.isDestroying && request === this.request) this.failed = true;
    } finally {
      if (!this.isDestroying && request === this.request) this.loading = false;
    }
  }

  <template>
    <section class="svdex-section users-directory directory" aria-label="People" {{didInsert this.reset}} {{didUpdate this.reset @organizationId}}>
      <DLoadMore @action={{this.load}} @enabled={{and this.hasMore (not this.failed)}} @isLoading={{this.loading}}>
        {{#if this.people.length}}<PeopleTable @items={{this.people}} />{{/if}}
      </DLoadMore>
      {{#if this.failed}}
        <p role="alert">People couldn’t be loaded.</p>
        <DButton @translatedLabel="Try again" @action={{this.load}} />
      {{else if this.loading}}
        <p role="status">Loading people…</p>
      {{else if (not this.people.length)}}
        <p class="svdex-section-empty">No current affiliations found.</p>
      {{/if}}
    </section>
  </template>
}
