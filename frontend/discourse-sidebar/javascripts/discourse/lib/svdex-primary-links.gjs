import { service } from "@ember/service";
import { isTopicsFeed } from "./svdex-topics-feed";

function matchesCategoryPath(category, path) {
  const url = category?.url;
  return Boolean(url && (path === url || path.startsWith(`${url}/`) || path.startsWith(`/tags${url}/`)));
}

function fundsContext(router) {
  const route = router.currentRoute;
  return ["funds", "independent-funds", "independent-fund"].includes(route?.name) ||
    route?.queryParams?.svdex_type === "fund" || route?.queryParams?.kind === "funds" ||
    (route?.attributes?.issuer_profile?.kind === "funds");
}

const companies = BaseLink => class extends BaseLink {
  @service site;
  get name() { return "svdex-companies"; }
  get currentWhen() {
    if (fundsContext(this.router)) return false;
    const path = (this.router.currentURL || "").split("?")[0];
    if (["companies", "independent-companies", "independent-company", "my-listings"]
      .includes(this.router.currentRouteName)) return true;
    if (/^\/securities(?:\/|$)/.test(path)) return true;
    const ids = [
      this.siteSettings.svdex_listings_category_id,
      this.siteSettings.svdex_public_offerings_category_id,
      this.site.svdex_private_offerings_category_id,
    ].map(Number);
    return this.site.categories.some(category => {
      const interest = category.slug === "interest" && !category.parent_category_id && !category.read_restricted;
      return (ids.includes(Number(category.id)) || interest) && matchesCategoryPath(category, path);
    });
  }
  get text() { return "Companies"; }
  get title() { return "Companies"; }
  get href() { return "/companies"; }
  get prefixValue() { return "building"; }
};

const funds = BaseLink => class extends BaseLink {
  get name() { return "svdex-funds"; }
  get text() { return "Funds"; }
  get title() { return this.text; }
  get href() { return "/fund-directory"; }
  get currentWhen() { return fundsContext(this.router); }
  get prefixValue() { return "layer-group"; }
};

const events = BaseLink => class extends BaseLink {
  @service site;
  get category() {
    return this.site.categories.find(category => Number(category.id) === Number(this.siteSettings.svdex_events_category_id));
  }
  get name() { return "svdex-events"; }
  get text() { return "Events"; }
  get title() { return "Events and community conversations"; }
  get href() { return this.category?.url || "/upcoming-events"; }
  get currentWhen() {
    return this.router.currentRouteName?.startsWith("discourse-post-event-upcoming-events") ||
      (this.category && this.router.currentURL?.split("?")[0].startsWith(this.category.url));
  }
  get prefixValue() { return "calendar-day"; }
  get shouldDisplay() { return this.siteSettings.discourse_events_enabled && this.siteSettings.discourse_post_event_enabled; }
};

const programs = BaseLink => class extends BaseLink {
  get name() { return "svdex-programs"; }
  get text() { return "Programs"; }
  get title() { return this.text; }
  get href() { return "/programs"; }
  get currentWhen() { return ["programs", "accelerator"].includes(this.router.currentRouteName); }
  get prefixValue() { return "rocket"; }
};

const news = BaseLink => class extends BaseLink {
  get name() { return "svdex-news"; }
  get text() { return "Updates"; }
  get title() { return this.text; }
  get href() { return "/latest?svdex_topics=1"; }
  get prefixValue() { return "comments"; }
  get currentWhen() {
    const url = this.router.currentURL;
    return Boolean(url && isTopicsFeed(new URL(url, window.location.origin)));
  }
};

const people = BaseLink => class extends BaseLink {
  get name() { return "svdex-people"; }
  get text() { return "People"; }
  get title() { return "People"; }
  get route() { return window.location.hostname === "localhost" && window.location.port === "4080" ? "independent-people" : "people"; }
  get query() { return { period: "all", order: "username", asc: true, name: null }; }
  get currentWhen() { return [this.route, "independent-person"].includes(this.router.currentRouteName); }
  get prefixValue() { return "user"; }
};

export function isMessagesRoute(routeName) {
  return /^chat\.(?:direct-messages|channels?|channel\..+)$/.test(routeName ?? "");
}

const messages = BaseLink => class extends BaseLink {
  @service chat;
  get name() { return "svdex-messages"; }
  get text() { return "Messages"; }
  get title() { return this.text; }
  get href() {
    if (!this.currentUser) return;
    if (this.chat.userCanChat && this.chat.userCanAccessDirectMessages) return "/chat/direct-messages";
    if (this.chat.userCanChat && this.siteSettings.enable_public_channels) return "/chat/channels";
    return `/u/${encodeURIComponent(this.currentUser.username)}/messages`;
  }
  get currentWhen() {
    return isMessagesRoute(this.router.currentRouteName) || this.router.currentURL?.split("?")[0] === this.href;
  }
  get prefixValue() { return "envelope"; }
  get shouldDisplay() { return Boolean(this.currentUser && this.siteSettings.svdex_companies_group_name); }
};

export default function primaryLinks(siteSettings, { header = false } = {}) {
  // Managed hosts can import the theme before the plugin that owns these routes.
  if (siteSettings.svdex_listings_category_id === undefined) return [events];
  const links = [companies, funds, people, programs, events, news];
  return header ? links : [...links, messages];
}
