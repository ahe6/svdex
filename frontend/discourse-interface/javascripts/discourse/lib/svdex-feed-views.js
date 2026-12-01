import { isOfferingCategory } from "./svdex-offering-categories.js";
import { isInterestCategory } from "./svdex-interest-topics.js";

const globalFeedRoute = /^discovery\.(latest|top|new|unread|unseen|hot|posted)$/;

export function isUpdatesFeed({ routeName, query }) {
  return routeName === "discovery.latest" ||
    (["1", "following"].includes(query?.svdex_topics) && globalFeedRoute.test(routeName || ""));
}

export const ISSUER_UPDATES_LIST = "issuer-updates";

export function isIssuerUpdates({ routeName, query }) {
  return query?.view === "updates" && ["independent-company", "securities-interest"].includes(routeName);
}

export function isEventsCategory(category, settings) {
  const id = Number(category?.id);
  return id > 0 && id === Number(settings.svdex_events_category_id);
}

export function isUntabbedCategory(category, settings, site) {
  return isOfferingCategory(category?.id, settings, site) ||
    isEventsCategory(category, settings);
}

export function isCommunityCategory(category) {
  return !category?.parent_category_id && ["discussion", "company-updates", "interest", "feedback"].includes(category?.slug);
}

export function hasSecuritiesDirectory(id, settings) {
  return Number(id) > 0 && [settings.svdex_listings_category_id, settings.svdex_public_offerings_category_id].some(value => Number(value) === Number(id));
}

export function feedViews({ category, tag, filterType, settings, site, routeName, query = {} }) {
  if (isUpdatesFeed({ routeName, query })) return null;
  if (routeName === "discovery.overview" || isUntabbedCategory(category, settings, site) ||
      isInterestCategory(category)) {
    return { selected: null, views: [] };
  }
  if (routeName?.startsWith("chat") || /(?:overview|upcoming-events)/.test(routeName || "")) return null;
  if (!["latest", "top"].includes(filterType)) return null;
  return { selected: filterType === "top" ? "top" : query.svdex_view || "latest", views: [["latest", "Latest"], ["activity", "Activity"], ["top", "Top"]] };
}

export function feedViewHref(path, query, view) {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(query || {})) {
    if (value === undefined || value === null || value === "" || ["page", "order", "ascending", "svdex_view", "period"].includes(key)) continue;
    params.set(key, Array.isArray(value) ? value.join(" ") : String(value));
  }
  if (view !== "top" && view !== "upcoming") params.set("svdex_view", view);
  return `${path}${params.size ? `?${params}` : ""}`;
}
