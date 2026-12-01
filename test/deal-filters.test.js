import test from "node:test";
import assert from "node:assert/strict";
import {
  dealFilterCount,
  dealFilterPath,
  dealFilters,
  sameDealFilters,
} from "../frontend/discourse-interface/javascripts/discourse/lib/svdex-deal-filters.js";

const category = { url: "/c/offerings/6" };

test("applying Deal criteria preserves sort and company search and resets pagination", () => {
  const url = "/c/offerings/6/none/l/top?period=yearly&svdex_company=Northstar&page=2";
  const filters = { security: "debt", valuation: "", exemption: "506b", type: "fund", affiliation: "svdex", manager: "14", tags: ["hardware", "northstar"], noTags: false };
  const result = new URL(dealFilterPath(url, { category }, filters), "https://svdex.invalid");
  assert.equal(result.pathname, "/c/offerings/6/none/l/top");
  assert.equal(result.searchParams.get("period"), "yearly");
  assert.equal(result.searchParams.get("svdex_company"), "Northstar");
  assert.equal(result.searchParams.get("page"), null);
  assert.equal(result.searchParams.get("match_all_tags"), "true");
  assert.equal(result.searchParams.get("svdex_exemption"), "506b");
  assert.equal(result.searchParams.get("svdex_type"), "fund");
  assert.equal(result.searchParams.get("svdex_affiliation"), "svdex");
  assert.equal(result.searchParams.get("svdex_manager"), "14");
  assert.equal(dealFilterCount(filters), 7);
  assert.deepEqual(dealFilters(result.href), filters);
});

test("editing security preserves the native tag route and its matching mode", () => {
  const url = "/tags/c/offerings/6/all/finance/13/l/latest?tags=finance+hardware&match_all_tags=false";
  const context = { category, tag: { name: "finance" } };
  const applied = dealFilters(url, context);
  assert.equal(dealFilterCount(applied), 2);
  assert.ok(sameDealFilters(applied, { ...applied, tags: ["hardware", "finance"] }));
  assert.equal(dealFilterPath(url, context, { ...applied, security: "equity" }),
    `${url}&svdex_security=equity`);
  assert.equal(dealFilterPath(url, context, { ...applied, tags: [] }), "/c/offerings/6/all/l/latest");
});

test("clearing a native untagged feed returns to the same category and sort", () => {
  const url = "/tags/c/offerings/6/none/l/top?svdex_valuation=undisclosed";
  const context = { category, tag: { name: "none" } };
  const applied = dealFilters(url, context);
  assert.equal(applied.noTags, true);
  assert.equal(dealFilterCount(applied), 2);
  assert.equal(dealFilterPath(url, context, { ...applied, valuation: "", noTags: false }), "/c/offerings/6/l/top");
});
