import { formatUsdAmount } from "./svdex-financial-format.js";
import { sectorLabel } from "./svdex-company-filters.js";
export function fundLife(company) {
  const start = Number(company.vintage_year);
  const term = company.fund_life?.trim();
  const years = term?.match(/^(\d{1,2})[- ]year(?: term)?$/i);
  if (start && years) return `${start}–${start + Number(years[1])}`;
  if (term && /^\d{4}\s*[–—-]\s*\d{4}$/.test(term)) return term.replace(/\s*[–—-]\s*/, "–");
  return [start || null, term].filter(Boolean).join(" · ") || "—";
}

export function directoryColumns(kind, includeInterest = true) {
  const columns = kind === "funds" ? [
    { key: "strategy", label: "Strategy" },
    { key: "people", label: "Key People" },
    { key: "aum", label: "AUM", filter: "svdex_aum" },
    { key: "fund_life", label: "Fund Life" },
    { key: "location", label: "Location", filter: "svdex_location" },
    { key: "open", label: "Open offerings", filter: "svdex_open" },
  ] : [
    { key: "sector", label: "Sector", filter: "svdex_sector" },
    { key: "people", label: "Key People" },
    { key: "funding", label: "Total funding", filter: "svdex_funding" },
    { key: "valuation", label: "Last valuation", filter: "svdex_valuation" },
    { key: "location", label: "Location" },
    { key: "open", label: "Open offerings", filter: "svdex_open" },
  ];
  if (includeInterest) {
    const interestColumns = [{ key: "buy_interest", label: "Buy interest", filter: "svdex_buy_interest", sort: "svdex_buy_interest" }];
    if (includeInterest !== "buy") interestColumns.push({ key: "sell_interest", label: "Sell interest", filter: "svdex_sell_interest", sort: "svdex_sell_interest" });
    columns.splice(kind === "funds" ? 3 : 4, 0, ...interestColumns);
  }
  return columns;
}
export const SCREENER_COLUMNS = [
  { key: "sector", label: "Sector" },
  { key: "people", label: "Key People" },
  { key: "valuation", label: "Last valuation", sort: "svdex_last_valuation" },
  { key: "buy_interest", label: "Buy interest", sort: "svdex_buy_interest", side: "buy" },
  { key: "sell_interest", label: "Sell interest", sort: "svdex_sell_interest", side: "sell" },
  { key: "activity", label: "Activity", sort: "svdex_market_activity" },
];

export function orderDirectoryColumns(columns, order, ascending, fallbackKey) {
  const sorted = columns.find(column => column.sort && column.sort === order);
  const first = sorted || columns.find(column => column.key === fallbackKey);
  if (!first) return columns;

  return [
    sorted ? { ...first, sortDirection: ascending ? "ascending" : "descending" } : first,
    ...columns.filter(column => column !== first),
  ];
}

export function directoryTrackStyle(columns) {
  const tracks = columns.map(({ key }) => `var(--svdex-track-${key})`);
  const style = `--svdex-directory-tracks: ${tracks.join(" ")};`;
  return columns[0]?.sortDirection ? `${style} --svdex-sorted-track: ${tracks[0]};` : style;
}

export function directoryFacts(company = {}, kind, includeInterest = true, columns = directoryColumns(kind || company.kind, includeInterest)) {
  const values = {
    buy_interest: formatUsdAmount(company.interest_totals?.buy, { cents: true }),
    sell_interest: formatUsdAmount(company.interest_totals?.sell, { cents: true }),
    sector: company.sector ? sectorLabel(company.sector.name) : "—",
    valuation: formatUsdAmount(company.last_valuation_usd), funding: formatUsdAmount(company.total_funding_usd),
    location: company.headquarters_country || "—", strategy: company.strategy_focus || "—",
    aum: formatUsdAmount(company.aum_usd),
    fund_life: fundLife(company),
    open: company.open_offerings ?? 0,
  };
  return columns.map(column => {
    return { ...column, value: values[column.key], people: column.key === "people",
      url: column.key === "sector" ? company.sector?.url : column.key === "open" && company.open_offerings > 0 ? company.open_offerings_url : null };
  });
}
