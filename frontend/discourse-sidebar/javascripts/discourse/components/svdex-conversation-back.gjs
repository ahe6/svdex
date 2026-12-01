import Component from "@glimmer/component";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import getURL from "discourse/lib/get-url";
import dIcon from "discourse/ui-kit/helpers/d-icon";

function isConversationRoute(name) {
  return name === "chat.new-message" || name === "chat.message" ||
    name === "chat.channel" || name?.startsWith("chat.channel.");
}

export default class ConversationBack extends Component {
  @service chat;
  @service router;
  @service site;

  @tracked origin;
  #lastLocation;

  constructor() {
    super(...arguments);
    if (this.site.mobileView) {
      this.rememberOrigin({});
      this.router.on("routeDidChange", this, this.rememberOrigin);
    }
  }

  willDestroy() {
    this.router.off("routeDidChange", this, this.rememberOrigin);
    super.willDestroy(...arguments);
  }

  rememberOrigin({ from, to, isAborted }) {
    if (isAborted) return;
    const { pathname, search, hash } = window.location;
    const location = pathname + search + hash;
    if (isConversationRoute(to?.name) && !isConversationRoute(from?.name)) {
      this.origin = from && this.#lastLocation !== location ? this.#lastLocation : undefined;
    }
    this.#lastLocation = location;
  }

  get visible() {
    return this.site.mobileView && isConversationRoute(this.router.currentRouteName);
  }

  get href() {
    return this.origin ?? getURL(this.chat.activeChannel?.isDirectMessageChannel ?
      "/chat/direct-messages" : "/chat/channels");
  }

  <template>
    {{#if this.visible}}
      <a class="btn-flat svdex-conversation-back" href={{this.href}}>{{dIcon "arrow-left"}}<span>Back</span></a>
    {{/if}}
  </template>
}
