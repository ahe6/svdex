export function offeringsCategory(site, settings) {
  const byId = id => site.categories.find(category => Number(category.id) === Number(id));
  const parent = byId(settings.svdex_listings_category_id);
  return byId(site.svdex_private_offerings_category_id)
    ? parent
    : byId(settings.svdex_public_offerings_category_id) || parent;
}

export function offeringDetailUrl(topicId) {
  return `/securities/interest/offering-${topicId}`;
}

export function fundBrowseContext(route) {
  const { kind, svdex_type: type, svdex_affiliation: affiliation, svdex_manager: manager } = route?.queryParams || {};
  return {
    fund: ["funds", "independent-funds"].includes(route?.name) || type === "fund" || kind === "funds",
    affiliation,
    manager,
  };
}

export function companyBrowseViews(site, settings, { fund, signedIn, affiliation, manager, mobile } = {}) {
  const offerings = offeringsCategory(site, settings);
  const filters = new URLSearchParams();
  if (fund && affiliation) filters.set("svdex_affiliation", affiliation);
  if (fund && manager) filters.set("svdex_manager", manager);
  const directory = fund ? "/fund-directory" : "/companies";
  const all = filters.size ? `${directory}?${filters}` : directory;
  const allLabel = mobile ? (fund ? "All Funds" : "All Companies") : "All";
  if (fund) filters.set("svdex_type", "fund");
  const scope = filters.size ? `?${filters}` : "";
  return [
    { key: "all", label: allLabel, url: all },
    offerings && { key: "offerings", label: "Offerings", url: `${offerings.url}${scope}` },
    signedIn && { key: "owned", label: "My Listings", url: fund ? "/my-listings?svdex_type=fund" : "/my-listings" },
  ].filter(Boolean);
}
