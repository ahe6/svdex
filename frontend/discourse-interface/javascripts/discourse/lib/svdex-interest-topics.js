export function isInterestCategory(category) {
  return category?.slug === "interest" && !category.parent_category_id && !category.read_restricted;
}

export function interestCategory(site) {
  return site.categories.find(isInterestCategory);
}

export function interestSide(query) {
  const side = query?.svdex_interest_side;
  return side === "buy" || side === "sell" ? side : null;
}

export function interestViewUrl(category, side) {
  return category && `${category.url}?svdex_interest_side=${side}`;
}

export function openInterestTopic(composer, category, side, subject) {
  const direction = side === "sell" ? "Sell" : "Buy";
  return composer.openNewTopic({
    category,
    title: subject ? `${direction} interest in ${subject}` : undefined,
    tags: `${direction.toLowerCase()}-interest`,
  });
}
