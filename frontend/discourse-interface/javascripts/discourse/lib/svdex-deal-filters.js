import { INSTRUMENTS } from "./svdex-offering-instruments.js";

export const EXEMPTIONS = [
  { id: "506b", name: "506(b)" },
  { id: "506c", name: "506(c)" },
];

export const VALUATIONS = [
  { id: "under-10m", name: "Under $10M" },
  { id: "10m-50m", name: "$10M to under $50M" },
  { id: "50m-250m", name: "$50M to under $250M" },
  { id: "250m-plus", name: "$250M and above" },
  { id: "undisclosed", name: "Undisclosed" },
];

export function dealFilters(url, { tag, additionalTags = [] } = {}) {
  const params = new URLSearchParams(url.split("?")[1]);
  const noTags = tag?.name === "none" || ["true", "1"].includes(params.get("no_tags"));
  const tags = new Set([
    tag?.name,
    ...(additionalTags || []).map(item => item?.name || item),
    ...(params.get("tags") || "").split(/\s+/),
  ].filter(name => name && name !== "none"));
  return {
    security: params.get("svdex_security") || "",
    valuation: params.get("svdex_valuation") || "",
    exemption: params.get("svdex_exemption") || "",
    type: params.get("svdex_type") || "",
    affiliation: params.get("svdex_affiliation") || "",
    manager: params.get("svdex_manager") || "",
    tags: noTags ? [] : [...tags],
    noTags,
  };
}

export function dealFilterCount({ security, valuation, exemption, type, affiliation, manager, tags, noTags }) {
  return [security, valuation, exemption, type, affiliation, manager].filter(Boolean).length + tags.length + Number(noTags);
}

export function dealFilterLabels({ security, valuation, exemption, affiliation, manager, tags, noTags }) {
  return [
    INSTRUMENTS.find(item => item.id === security)?.name,
    VALUATIONS.find(item => item.id === valuation)?.name,
    EXEMPTIONS.find(item => item.id === exemption)?.name,
    affiliation === "svdex" ? "SVDEX-affiliated" : null,
    manager ? "Fund manager" : null,
    ...tags,
    noTags ? "No tags" : null,
  ].filter(Boolean);
}

function sameTagFilters(a, b) {
  return a.noTags === b.noTags && a.tags.length === b.tags.length && a.tags.every(tag => b.tags.includes(tag));
}

export function sameDealFilters(a, b) {
  return ["security", "valuation", "exemption", "type", "affiliation", "manager"].every(key => a[key] === b[key]) && sameTagFilters(a, b);
}

export function dealFilterPath(url, context, filters) {
  let [pathname, search] = url.split("?");
  const params = new URLSearchParams(search);
  params.delete("page");
  for (const key of ["security", "valuation", "exemption", "type", "affiliation", "manager"]) {
    const value = filters[key];
    if (value) params.set(`svdex_${key}`, value);
    else params.delete(`svdex_${key}`);
  }

  if (!sameTagFilters(dealFilters(url, context), filters)) {
    for (const key of ["tags", "match_all_tags", "no_tags"]) params.delete(key);
    if (pathname.startsWith("/tags/")) {
      const sort = pathname.match(/\/l\/(latest|top|new|unread|unseen|hot|posted)$/)?.[0] || "";
      const tagPath = pathname.slice(`/tags${context.category.url}`.length);
      const scope = tagPath.startsWith("/all/") ? "/all" : context.noSubcategories ? "/none" : "";
      pathname = `${context.category.url}${scope}${sort}`;
    }
    if (filters.noTags) {
      params.set("no_tags", "true");
    } else if (filters.tags.length) {
      params.set("tags", filters.tags.join(" "));
      params.set("match_all_tags", "true");
    }
  }
  return `${pathname}${params.size ? `?${params}` : ""}`;
}
