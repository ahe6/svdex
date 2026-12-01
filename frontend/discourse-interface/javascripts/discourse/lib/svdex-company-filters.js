export const COMPANY_FILTER_KEYS = ["svdex_sector", "svdex_funding", "svdex_valuation", "svdex_stage", "svdex_strategy", "svdex_location", "svdex_open", "svdex_type", "svdex_aum", "svdex_buy_interest", "svdex_sell_interest", "svdex_affiliation", "svdex_manager"];
export const MONEY_RANGES = [
  { id: "under_1m", name: "Under $1M" }, { id: "1m_10m", name: "$1M–$10M" },
  { id: "10m_100m", name: "$10M–$100M" }, { id: "100m_1b", name: "$100M–$1B" },
  { id: "over_1b", name: "$1B or more" }, { id: "undisclosed", name: "Undisclosed" },
];
export const OPEN_OFFERING_OPTIONS = [{ id: "yes", name: "Yes" }, { id: "no", name: "No" }];
export const COMPANY_STAGE_PRESETS = [
  ["Pre-seed"], ["Seed"], ["Series A"], ["Series B"], ["Series C+"], ["Main Street"],
  ["Lower middle market", "LMM"], ["Middle market", "MM"], ["Upper middle market", "UMM+"],
];
export function defaultCompanyOrder(kind) {
  return kind === "funds" ? "svdex_aum" : "svdex_last_valuation";
}
export function screenerOrder(order) {
  return ["username", "svdex_total_funding", "svdex_last_valuation", "svdex_aum", "svdex_buy_interest",
    "svdex_sell_interest", "svdex_market_activity"].includes(order) ? order : "svdex_market";
}

export function sectorLabel(name) {
  return name.toLowerCase() === "ai" ? "AI" : name.charAt(0).toLocaleUpperCase() + name.slice(1);
}
