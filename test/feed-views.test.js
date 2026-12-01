import test from "node:test";
import assert from "node:assert/strict";
import { feedViews, feedViewHref, isUpdatesFeed, isCommunityCategory } from "../frontend/discourse-interface/javascripts/discourse/lib/svdex-feed-views.js";
test("Deals and Events have no feed tabs", () => {
  const context = { filterType: "latest", settings: { svdex_events_category_id: 124 }, routeName: "discovery.category" };
  const settings = {
    ...context.settings,
    svdex_listings_category_id: 6,
    svdex_public_offerings_category_id: 66,
  };
  const site = { svdex_private_offerings_category_id: 67 };
  for (const category of [{ id: 6 }, { id: 66 }, { id: 67 }]) {
    assert.deepEqual(feedViews({ ...context, settings, site, category }), { selected: null, views: [] });
  }
  const events = { ...context, category: { id: 124 } };
  for (const view of [events, { ...events, query: { svdex_view: "past" } },
    { ...events, routeName: "discourse-post-event-upcoming-events", filterType: "svdex-events-calendar" }]) {
    assert.deepEqual(feedViews(view), { selected: null, views: [] });
  }
});
test("view links preserve filters while clearing stale pagination and column ordering", () => {
  const query = { tags: ["finance", "research"], search: "optics", page: 2, order: "views", ascending: true, svdex_view: "activity" };
  const latest = new URL(feedViewHref("/c/discussion/5/l/latest", query, "latest"), "https://svdex.invalid");
  assert.equal(latest.searchParams.get("svdex_view"), "latest");
  assert.equal(latest.searchParams.get("tags"), "finance research");
  assert.equal(latest.searchParams.has("page"), false);
  assert.equal(latest.searchParams.has("order"), false);
  const top = new URL(feedViewHref("/c/discussion/5/l/top", query, "top"), latest.origin);
  assert.equal(top.searchParams.has("svdex_view"), false);
});

test("Latest and Following share the Updates route", () => {
  const routeName = "discovery.latest";
  assert.equal(isUpdatesFeed({ routeName }), true);
  assert.equal(isUpdatesFeed({ routeName, query: { svdex_topics: "following" } }), true);
  assert.equal(feedViews({ routeName }), null);
  assert.equal(isUpdatesFeed({ routeName: "discovery.top" }), false);
  assert.equal(isUpdatesFeed({ routeName: "discovery.category", query: { svdex_topics: "1" } }), false);
});

test("Community feeds are their own top-level categories", () => {
  const slugs = ["interest", "feedback", "discussion", "company-updates"];
  const categories = slugs.map((slug, id) => ({ id: id + 1, slug }));
  assert.ok(categories.every(isCommunityCategory));
  assert.equal(isCommunityCategory({ slug: "interest", parent_category_id: 99 }), false);
  assert.equal(isCommunityCategory({ slug: "events" }), false);
});
