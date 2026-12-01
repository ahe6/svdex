import Component from "@glimmer/component";
import { action } from "@ember/object";
import { fn } from "@ember/helper";
import { service } from "@ember/service";
import DiscourseURL from "discourse/lib/url";
import DButton from "discourse/ui-kit/d-button";
import MarketTopicForm from "./svdex-market-topic-form.gjs";
import { fundBrowseContext } from "../lib/svdex-securities-urls";

const InterestButtons = <template>
  <div role="group" aria-label="Post interest" class="svdex-interest-action-pair">
    <DButton class="btn-default svdex-interest-action--buy" @translatedLabel={{@buyLabel}} @translatedAriaLabel="Post buy interest" @action={{fn @onOpen "buy"}} />
    <DButton class="btn-default svdex-interest-action--sell" @translatedLabel={{@sellLabel}} @translatedAriaLabel="Post sell interest" @action={{fn @onOpen "sell"}} />
  </div>
</template>;

export default class DirectoryInterestAction extends Component {
  @service currentUser;
  @service modal;
  @service siteSettings;
  @service router;
  @service("svdex-sidebar-actions") sidebarActions;

  get independent() {
    return this.args.controller?.independentProfiles ??
      (window.location.hostname === "localhost" && window.location.port === "4080");
  }

  get visible() { return this.siteSettings.svdex_interest_enabled && !fundBrowseContext(this.router.currentRoute).fund; }

  @action open(side) {
    if (!this.currentUser) return DiscourseURL.routeTo("/login");
    return this.modal.show(MarketTopicForm, { model: {
      independent: this.independent,
      side,
      onPost: url => DiscourseURL.routeTo(url),
    } });
  }

  <template>
    {{#if (and (or @inSidebar this.sidebarActions.create) this.visible)}}
      <section class="svdex-directory-interest-actions" aria-label={{or @heading "Post interest"}}>
        {{#if @heading}}<h3>{{@heading}}</h3>{{/if}}
        <InterestButtons @onOpen={{this.open}} @buyLabel={{if @heading "Buy" "Place Bid"}} @sellLabel={{if @heading "Sell" "Place Ask"}} />
      </section>
    {{/if}}
  </template>
}
