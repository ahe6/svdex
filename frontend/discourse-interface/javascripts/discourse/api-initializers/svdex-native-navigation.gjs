import { apiInitializer } from "discourse/lib/api";
import { scheduleOnce } from "@ember/runloop";
import { service } from "@ember/service";
import { rememberDirectory } from "../lib/svdex-directory-history";

const CHAT_PANEL = Symbol("svdex-chat-panel");

// Generic native navigation stays usable even when the SVDEX backend is absent.
export default apiInitializer(api => {
  const workspace = api.container.lookup("service:svdex-chat-workspace");
  const router = api.container.lookup("service:router");
  const historyStore = api.container.lookup("service:history-store");
  api.container.lookup("service:svdex-browse-return");
  rememberDirectory(api, router, historyStore);
  const lists = ["chat.direct-messages", "chat.channels"];
  router.on("routeWillChange", ({ from, to }) => {
    if (lists.includes(from?.name) && !lists.includes(to?.name)) {
      historyStore.set(CHAT_PANEL, workspace.showPeople);
      workspace.showPeople = false;
    }
  });
  router.on("routeDidChange", transition => {
    if (transition.isAborted || !lists.includes(transition.to?.name)) return;
    const hash = window.location.hash;
    const saved = historyStore.isPoppedState && historyStore.get(CHAT_PANEL);
    workspace.selectPeople(hash === "#people" || Boolean(saved) || workspace.showPeople);
  });

  // These shortcuts enter the shared chat layout with a different tab selected.
  document.addEventListener("click", event => {
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;

    const sidebarChat = event.target.closest?.('[data-list-item-name="svdex-messages"] a[href^="/chat/"], [data-list-item-name="svdex-channels"] a');
    const headerChat = event.target.closest?.('.chat-header-icon a[href^="/chat"]');
    if (sidebarChat || headerChat) {
      workspace.selectPeople(false);
      api.container.lookup("service:chat-state-manager")?.prefersFullPage();
    }
  }, true);

  api.modifyClass("route:chat.index", {
    pluginId: "svdex-chat-overview",
    redirect() {
      if (this.chat.userCanAccessDirectMessages) return this.router.replaceWith("chat.direct-messages");
      if (this.siteSettings.enable_public_channels) return this.router.replaceWith("chat.channels");
      return this._super(...arguments);
    },
  });

  // Keep the native lists on both viewports. The upstream desktop redirect
  // would skip the list; the upstream guest redirect still protects DMs.
  const chatListRoute = Base => class extends Base {
    beforeModel() {
      if (this.routeName === "chat.direct-messages" && !this.currentUser) {
        return super.beforeModel(...arguments);
      }
    }

    setupController(controller, model) {
      this.templateName = "svdex-chat-list";
      super.setupController(controller, model);
    }
  };
  chatListRoute.pluginId = "svdex-chat-list";
  api.modifyClass("route:chat.channels", chatListRoute);
  api.modifyClass("route:chat.direct-messages", chatListRoute);

  // Reuse the mobile row's native excerpt in the full-page desktop inbox.
  const desktopMessagePreview = Base => class extends Base {
    @service router;
    @service chatStateManager;

    get shouldRenderLastMessage() {
      const channel = this.args.channel;
      return super.shouldRenderLastMessage ||
        (this.chatStateManager.isFullPageActive &&
          this.router.currentRouteName === "chat.direct-messages" &&
          channel.isDirectMessageChannel && channel.lastMessage);
    }
  };
  desktopMessagePreview.pluginId = "svdex-dm-preview";
  api.modifyClass("component:chat-channel-row", desktopMessagePreview);

  api.modifyClass("component:tag-drop", {
    pluginId: "svdex-sidebar",
    modifyNoSelection() {
      const content = this._super(...arguments);
      return this.tag?.name === "none" ? content : { ...content, name: "tags" };
    },
  });

  // Only the directory heading is renamed; other tag labels stay native.
  const renameTagsHeading = () => {
    const heading = document.querySelector(".tags-index .tags-controls > h2");
    if (heading) heading.textContent = "All tags";
    if (api.container.lookup("service:router").currentRouteName === "discovery.overview") {
      const directoryHeading = document.querySelector("#topic-list-heading");
      if (directoryHeading) directoryHeading.textContent = "Categories";
    }
  };
  api.onPageChange(() => scheduleOnce("afterRender", null, renameTagsHeading));


});
