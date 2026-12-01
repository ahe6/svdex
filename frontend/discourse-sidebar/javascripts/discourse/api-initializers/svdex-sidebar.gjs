import { service } from "@ember/service";
import { scheduleOnce } from "@ember/runloop";
import { apiInitializer } from "discourse/lib/api";
import FAQSectionLink from "discourse/lib/sidebar/common/community-section/faq-section-link";
import AboutSectionLink from "discourse/lib/sidebar/common/community-section/about-section-link";
import BadgesSectionLink from "discourse/lib/sidebar/common/community-section/badges-section-link";
import GroupsSectionLink from "discourse/lib/sidebar/common/community-section/groups-section-link";
import UsersSectionLink from "discourse/lib/sidebar/common/community-section/users-section-link";
import ReviewSectionLink from "discourse/lib/sidebar/user/community-section/review-section-link";
import AdminSectionLink from "discourse/lib/sidebar/user/community-section/admin-section-link";
import InviteSectionLink from "discourse/lib/sidebar/user/community-section/invite-section-link";
import { MAIN_PANEL } from "discourse/lib/sidebar/panels";
import SvdexPrimaryNavigation from "../components/svdex-primary-navigation";
import primaryLinks, { isMessagesRoute } from "../lib/svdex-primary-links.gjs";

export default apiInitializer((api) => {
  // Core leaves anonymous visitors without a colorMode until they choose one.
  // Initialize its native automatic mode so the selector has a valid label.
  const initializeNativeColorMode = () => {
    const color = api.container.lookup("service:interface-color");
    if (color.selectorAvailable && color.colorMode === undefined) {
      color.useAutoMode({ adjustStylesheets: false });
    }
  };
  api.onPageChange(() => scheduleOnce("afterRender", null, initializeNativeColorMode));

  const router = api.container.lookup("service:router");
  const site = api.container.lookup("service:site");
  const siteSettings = api.container.lookup("service:site-settings");
  api.registerValueTransformer("sidebar-panel", ({ value }) => {
    // Core also resolves the panel during startup, before any page is displayed.
    if (value === MAIN_PANEL || !siteSettings.svdex_companies_group_name || !router.currentRoute) return value;
    if (site.mobileView || (api.getCurrentUser() && isMessagesRoute(router.currentRouteName))) return MAIN_PANEL;
    return value;
  });

  for (const factory of primaryLinks(siteSettings)) {
    api.addCommunitySectionLink(factory);
  }
  api.renderAfterWrapperOutlet("home-logo-wrapper", SvdexPrimaryNavigation);

  api.addCommunitySectionLink(() => class extends FAQSectionLink {
    get shouldDisplay() { return false; }
  }, true);
  for (const [name, text, property, icon] of [
    ["svdex-terms", "Terms", "tos_url", "file-lines"],
    ["svdex-privacy", "Privacy", "privacy_policy_url", "shield-halved"],
  ]) {
    api.addCommunitySectionLink(BaseLink => class extends BaseLink {
      @service site;
      get name() { return name; }
      get text() { return text; }
      get title() { return text; }
      get href() { return this.site[property]; }
      get prefixValue() { return icon; }
      get shouldDisplay() { return Boolean(this.href); }
    }, true);
  }
  api.addCommunitySectionLink(() => class extends AboutSectionLink {
    get text() { return "About"; }
    get shouldDisplay() { return false; }
  }, true);
  api.addCommunitySectionLink(BaseLink => class extends BaseLink {
    @service site;
    get category() { return this.site.categories.find(category => Number(category.id) === Number(this.siteSettings.svdex_help_category_id)); }
    get name() { return "svdex-help"; }
    get text() { return this.category?.name || "Feedback"; }
    get title() { return this.category?.name || "Feedback"; }
    get href() { return this.category?.url; }
    get prefixValue() { return "circle-question"; }
    get shouldDisplay() { return Boolean(this.category); }
  }, true);
  api.addCommunitySectionLink(BaseLink => class extends BaseLink {
    @service chat;
    get name() { return "svdex-channels"; }
    get text() { return "Channels"; }
    get title() { return this.text; }
    get route() { return "chat.channels"; }
    get prefixValue() { return "comments"; }
    get currentWhen() { return this.router.currentRouteName === "chat.channels"; }
    get shouldDisplay() {
      return Boolean(this.siteSettings.chat_enabled && this.siteSettings.enable_public_channels && this.chat?.canSubscribeToChat);
    }
  }, true);
  api.addCommunitySectionLink(BaseLink => class extends BaseLink {
    get name() { return "svdex-categories"; }
    get text() { return "Categories"; }
    get title() { return "Categories"; }
    get href() { return "/all-forums"; }
    get prefixValue() { return "layer-group"; }
    get currentWhen() { return this.router.currentRouteName === "discovery.overview"; }
    get shouldDisplay() { return this.siteSettings.svdex_listings_category_id !== undefined; }
  }, true);
  api.addCommunitySectionLink({
    name: "svdex-index", text: "All tags", title: "All tags", href: "/tags", icon: "tags",
  }, true);
  const personalLink = (name, text, route, icon) => api.addCommunitySectionLink(BaseLink => class extends BaseLink {
    get name() { return name; }
    get text() { return text; }
    get title() { return text; }
    get route() { return route; }
    get model() { return this.currentUser; }
    get prefixValue() { return icon; }
    get shouldDisplay() { return Boolean(this.currentUser); }
  });

  personalLink("svdex-profile", "Profile", "user.summary", "user");
  api.addCommunitySectionLink(BaseLink => class extends BaseLink {
    @service site;
    get name() { return "my-posts"; }
    get text() { return "My posts"; }
    get title() { return "View your posts"; }
    get route() { return "userActivity.index"; }
    get currentWhen() {
      const route = this.router.currentRouteName;
      return ["userActivity.index", "userActivity.topics"].includes(route) && this.router.isActive(route, this.currentUser);
    }
    get model() { return this.currentUser; }
    get prefixValue() { return "file-lines"; }
    get shouldDisplay() { return Boolean(this.currentUser && !this.site.mobileView); }
  });
  personalLink("svdex-replies", "My replies", "userActivity.replies", "reply");
  personalLink("svdex-read", "Read", "userActivity.read", "clock-rotate-left");
  personalLink("svdex-likes", "My likes", "userActivity.likesGiven", "heart");
  personalLink("svdex-bookmarks", "Bookmarks", "userActivity.bookmarks", "bookmark");
  personalLink("svdex-notifications", "Notifications", "userNotifications.index", "bell");
  personalLink("svdex-settings", "Settings", "preferences", "gear");
  api.addCommunitySectionLink(() => class extends BadgesSectionLink {
    get text() { return "Badges"; }
  }, true);

  api.addCommunitySectionLink(() => class extends UsersSectionLink {
    get text() { return "Users"; }
    get title() { return "Users"; }
  }, true);
  api.addCommunitySectionLink(() => class extends GroupsSectionLink {
    get text() { return "Groups"; }
  }, true);
  api.addCommunitySectionLink(() => class extends ReviewSectionLink {
    get shouldDisplay() { return false; }
  });
  api.addCommunitySectionLink(() => class extends AdminSectionLink {
    get shouldDisplay() { return false; }
  });
  api.addSidebarSection(Section => class extends Section {
    name = "svdex-staff";
    text = "Staff";

    get displaySection() { return Boolean(api.getCurrentUser()?.staff); }
    get links() {
      if (!this.displaySection) return [];
      return [
        new ReviewSectionLink(api.container, { overriddenName: "Review" }),
        new AdminSectionLink(api.container, { overriddenName: "Admin" }),
      ].filter(link => link.shouldDisplay);
    }
  });
  api.addCommunitySectionLink(() => class extends InviteSectionLink {
    constructor(owner, options) { super(owner, { ...options, overriddenName: "Invite" }); }
  });
});
