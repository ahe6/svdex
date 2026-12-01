import { action } from "@ember/object";
import { apiInitializer } from "discourse/lib/api";
import { service } from "@ember/service";
import ConversationBack from "../components/svdex-conversation-back.gjs";

const chatListRoutes = new Set(["chat.direct-messages", "chat.channels"]);

function usesStandardMobileHeader({ site, router }) {
  return site.mobileView && chatListRoutes.has(router.currentRouteName);
}

const initializer = apiInitializer(api => {
  const MobileChatHeader = Base => class extends Base {
    get shouldRender() {
      return !usesStandardMobileHeader(this) && super.shouldRender;
    }
  };
  MobileChatHeader.pluginId = "svdex-mobile-chat-header";
  api.modifyClass("component:chat-header", MobileChatHeader);
  api.renderAfterWrapperOutlet("home-logo-wrapper", ConversationBack);

  const chatIcon = api.headerIcons.resolve().find(entry => entry.key === "chat");
  if (!chatIcon) return;

  class ChatHeaderIcon extends chatIcon.value {
    @service chat;

    get isActive() {
      return !usesStandardMobileHeader(this) && super.isActive;
    }

    get opensChat() {
      return usesStandardMobileHeader(this) ||
        !this.chatStateManager.isFullPageActive || this.chatSeparateSidebarMode.never;
    }

    get targetUrl() {
      if (!this.opensChat) return super.targetUrl;
      return this.chat.userCanAccessDirectMessages ? "/chat/direct-messages" : "/chat";
    }

    get title() {
      return this.opensChat && this.chat.userCanAccessDirectMessages ? "Messages" : super.title;
    }

    @action openChat() {
      if (this.opensChat) this.chatStateManager.prefersFullPage();
      return super.openChat();
    }
  }

  api.headerIcons.replace("chat", ChatHeaderIcon);
});

export default { ...initializer, after: ["inject-objects", "chat-setup"] };
