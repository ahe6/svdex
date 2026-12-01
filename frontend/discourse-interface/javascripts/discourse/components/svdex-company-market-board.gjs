import Component from "@glimmer/component";
import { action } from "@ember/object";
import { concat, fn, get } from "@ember/helper";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DiscourseURL from "discourse/lib/url";
import DButton from "discourse/ui-kit/d-button";
import MarketTopicForm from "./svdex-market-topic-form.gjs";
import MarketBoardSide, { BID_BOARD, ASK_BOARD } from "./svdex-market-board-side.gjs";

export default class CompanyMarketBoard extends Component {
  @service currentUser;
  @service dialog;
  @service modal;
  @service siteSettings;
  @tracked data;
  @tracked failed = false;
  @tracked pending = true;
  request = 0;
  get sides() { return this.args.fund ? [BID_BOARD] : [BID_BOARD, ASK_BOARD]; }

  get endpoint() { return `/listings/market-topics/${this.args.target}`; }

  @action async load() {
    const request = ++this.request;
    this.pending = true;
    this.failed = false;
    try {
      const data = await ajax(`${this.endpoint}.json`);
      if (!this.isDestroying && request === this.request) this.data = data;
    } catch {
      if (!this.isDestroying && request === this.request) {
        this.data = null;
        this.failed = true;
      }
    } finally {
      if (!this.isDestroying && request === this.request) this.pending = false;
    }
  }

  @action place(side) {
    if (!this.currentUser) return DiscourseURL.routeTo("/login");
    this.modal.show(MarketTopicForm, { model: {
      side, target: this.args.target, name: this.args.name, permissions: this.data, fund: this.args.fund,
      onPost: () => this.load(),
    } });
  }

  @action withdraw(topic) {
    this.dialog.yesNoConfirm({
      message: "Close this interest post?",
      didConfirm: async () => {
        try {
          await ajax(`${this.endpoint}/${topic.id}.json`, { type: "DELETE" });
          await this.load();
        } catch (error) {
          popupAjaxError(error);
        }
      },
    });
  }

  <template>
    <div class="svdex-company-market" {{didInsert this.load}} {{didUpdate this.load @target}} aria-busy={{if this.pending "true" "false"}}>
      {{#if this.failed}}
        <p role="alert">{{if @fund "Bids could not be loaded." "Bids and asks could not be loaded."}}</p>
        <DButton class="btn-flat" @translatedLabel="Try again" @action={{this.load}} />
      {{else}}
        {{#each this.sides as |side|}}
          <MarketBoardSide @side={{side}} @rows={{get this.data.boards side.key}} @pending={{this.pending}}
            @total={{get this.data.published (concat side.key "_cents")}}
            @minimum={{get this.data.published (concat side.key "_minimum")}}
            @publicOnly={{and (eq side.key "sell") this.data.asks_public_only}} @onWithdraw={{this.withdraw}}>
            {{#if this.siteSettings.svdex_interest_enabled}}
              <DButton class="btn-flat svdex-market-post" @icon="plus" @translatedLabel={{side.button}} @action={{fn this.place side.key}} />
            {{/if}}
          </MarketBoardSide>
        {{/each}}
      {{/if}}
    </div>
  </template>
}
