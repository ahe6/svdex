export function isOfferingCategory(id, settings, site) {
  return Number(id) > 0 && [settings.svdex_listings_category_id, settings.svdex_public_offerings_category_id, site?.svdex_private_offerings_category_id].some(value => Number(value) === Number(id));
}

export function isCategoryListPath(category, path) {
  const url = category.url;
  return path === url || path.startsWith(`${url}/`) || path.startsWith(`/tags${url}/`);
}

export function composerCategoryScope(categoryId, settings, discussionId, originUrl = "", site) {
  const path = originUrl.split("?")[0].replace(/\/$/, "") || "/";
  if (originUrl && (path === "/" || /^\/(latest|top|all-forums|new|unread|unseen|hot|posted)(\/|$)/.test(path))) return "community";
  if (isOfferingCategory(categoryId, settings, site)) return "offerings";
  return Number(categoryId) > 0 && Number(categoryId) === Number(discussionId) ? "community" : "unrestricted";
}
export function composerCategoryChoices(content, scope, settings, site) {
  const parent = Number(settings.svdex_listings_category_id);
  const children = [Number(settings.svdex_public_offerings_category_id), Number(site?.svdex_private_offerings_category_id)];
  return content.filter(category => {
    const id = Number(category.id);
    if (id === parent) return false;
    if (scope === "offerings") return children.includes(id);
    if (scope === "community") {
      return !isOfferingCategory(id, settings, site);
    }
    return true;
  });
}
