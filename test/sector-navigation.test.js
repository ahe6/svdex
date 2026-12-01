import test from "node:test";
import assert from "node:assert/strict";
import { sectorDestination, usesSectorFilter, isOverviewDirectory } from "../frontend/discourse-interface/javascripts/discourse/lib/svdex-sector-navigation.js";
const sectors = ["finance", "hardware"];
const parse = args => new URL(sectorDestination({ sectorNames: sectors, ...args }), "https://svdex.invalid");

test("changing an offering sector retains company tags and offering filters", () => {
  const url = parse({ url: "/c/offerings/6?tags=svdex%20finance&svdex_company=SVDEX&svdex_valuation=10m-50m", category: {url:"/c/offerings/6"}, value: "hardware" });
  assert.equal(url.pathname, "/c/offerings/6");
  assert.equal(url.searchParams.get("tags"), "svdex hardware");
  assert.equal(url.searchParams.get("svdex_company"), "SVDEX");
  assert.equal(url.searchParams.get("svdex_valuation"), "10m-50m");
});
test("clearing a sector in a native tag route returns to its category without the old sector", () => {
  const url = parse({ url: "/tags/c/discussion/5/finance/6/l/top?tags=finance%20svdex&period=monthly", category: {url:"/c/discussion/5"}, mainTag: "finance", value: null });
  assert.equal(url.pathname, "/c/discussion/5/l/top");
  assert.equal(url.searchParams.get("tags"), "svdex");
  assert.equal(url.searchParams.get("period"), "monthly");
});
test("The simple sector selector serves Discussion; Offerings uses full filters", () => {
  assert.equal(usesSectorFilter(null, "discovery.latest"), false);
  assert.equal(usesSectorFilter({id:85}, "discovery.category"), false);
  assert.equal(usesSectorFilter({slug:"discussion"}, "discovery.category"), true);
  assert.equal(usesSectorFilter({slug:"events",id:124}, "discovery.category"), false);
  assert.equal(usesSectorFilter(null, "companies"), false);
});

test("overview directories omit sector selection even with a discussion category", () => {
  assert.equal(isOverviewDirectory("discovery.overview"), true);
  assert.equal(usesSectorFilter(null, "discovery.overview"), false);
  assert.equal(isOverviewDirectory("discovery.latest"), false);
  assert.equal(usesSectorFilter({slug:"discussion"}, "chat.channel"), false);
});
