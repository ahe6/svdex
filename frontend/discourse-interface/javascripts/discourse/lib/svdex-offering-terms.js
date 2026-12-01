import { compactOfferFact, listingFigures } from "./svdex-home-offer-figures.js";
import { formatFinancialAmount } from "./svdex-financial-format.js";
import { isInterestCategory } from "./svdex-interest-topics.js";

function statedTerms(text) {
  const [primary, ...details] = text.split(/\s+·\s+/);
  return { primary, secondary: details.join(" · "), progress: null, missing: false };
}

export function interestTerms(excerpt) {
  const text = excerpt?.trim().match(/^Terms:\s*([^\r\n<]+)/i)?.[1].trim();
  return text ? statedTerms(text) : { primary: "Terms not specified", secondary: "", progress: null, missing: true };
}

function amount(value) {
  const match = String(value ?? "").trim().match(/^(USD|EUR|GBP|[$€£])?\s*(\d+(?:,\d{3})*(?:\.\d+)?)\s*([KMB])?\s*(USD|EUR|GBP)?$/i);
  if (!match || (match[1] && match[4])) return null;
  const currencies = { $: "USD", "€": "EUR", "£": "GBP" };
  const currency = match[1] || match[4] || "";
  return {
    currency: currencies[currency] || currency.toUpperCase(),
    value: Number(match[2].replaceAll(",", "")) * ({ K: 1e3, M: 1e6, B: 1e9 }[match[3]?.toUpperCase()] || 1),
  };
}

function displayAmount(value) {
  return formatFinancialAmount(value).replace(/^USD\s+/, "$");
}

function fundingProgress(data) {
  const raised = amount(data?.funds_raised);
  const target = amount(data?.offering_size);
  if (!raised || !target || raised.currency !== target.currency || target.value <= 0 ||
      !Number.isFinite(raised.value) || !Number.isFinite(target.value)) return null;
  return Math.min(100, Math.max(0, raised.value / target.value * 100));
}

// Dedicated desktop terms and compact mobile previews share instrument-first content.
// Offering progress never uses company-wide total funding as its numerator.
export function offeringTerms(data, title = "") {
  if (data?.deal_type === "secondary" && data.terms?.trim()) return statedTerms(data.terms.trim());
  const facts = new Map(listingFigures(data).map(fact => [fact.key, fact]));
  const primaryKey = ["valuation_cap", "strike_price", "valuation", "interest_rate", "conversion_discount"].find(key => facts.has(key));
  const primary = primaryKey ? compactOfferFact(facts.get(primaryKey)) : "Price not set";
  const secondaryKeys = primaryKey === "valuation_cap" ? ["conversion_discount", "interest_rate"] : primaryKey === "strike_price" ? ["expiration"] : ["interest_rate", "offering_size", "minimum"];
  let secondary = secondaryKeys.filter(key => key !== primaryKey && facts.has(key)).slice(0, 2).map(key => compactOfferFact(facts.get(key))).join(" · ");
  const progress = primaryKey === "valuation" ? fundingProgress(data) : null;
  if (progress !== null) {
    secondary = `${displayAmount(data.funds_raised)} of ${displayAmount(data.offering_size)} raised`;
  }
  if (!secondary) {
    const instrumentLabels = { equity: "Equity", safe: "SAFE", convertible_note: "Convertible note", debt: "Debt", warrant: "Warrant", other: "" };
    secondary = data?.instrument_type && Object.hasOwn(instrumentLabels, data.instrument_type)
      ? data?.terms?.trim() || instrumentLabels[data.instrument_type]
      : /\bSAFE\b/i.test(title) ? "SAFE" : /^secondary\b/i.test(data?.summary || "") ? "Secondary" : data?.terms?.trim() || "";
  }
  return { primary, secondary, progress, missing: !primaryKey };
}

export function offeringTableTerms(data) {
  const facts = new Map(listingFigures(data).map(fact => [fact.key, fact]));
  const quoteKeys = ["valuation_cap", "strike_price", "valuation", "interest_rate", "conversion_discount", "expiration"];
  const [primary, ...otherTerms] = quoteKeys.filter(key => facts.has(key)).map(key => compactOfferFact(facts.get(key)));
  const terms = data?.deal_type === "secondary" && data.terms?.trim()
    ? statedTerms(data.terms.trim())
    : { primary: primary || facts.get("terms")?.value || "—", secondary: otherTerms.join(" · ") };
  const target = facts.get("offering_size");
  const minimum = facts.get("minimum");
  const targetValue = target?.value.replace(/^USD\s+/, "$");
  const raised = data?.deal_type !== "secondary" && fundingProgress(data) !== null ? displayAmount(data.funds_raised) : null;
  const targetDisplay = raised ? `${raised} / ${targetValue}` : targetValue;
  const targetLabel = raised ? `${raised} raised of ${targetValue} target` : null;
  return {
    ...terms,
    target: targetDisplay,
    targetLabel,
    minimum: minimum?.value.replace(/^USD\s+/, "$"),
    compactAmounts: [raised ? `${targetDisplay} funded` : target && compactOfferFact(target), minimum && compactOfferFact(minimum)].filter(Boolean).join(" · "),
  };
}

const EXEMPTION_LABELS = new Map([["506b", "506(b)"], ["506c", "506(c)"], ["4a7", "4(a)(7)"]]);

export function offeringDisplayTitle(title) {
  return title.replace(/\s*\(private\)\s*$/i, "");
}

export function offeringExemption(topic) {
  const labels = new Set((topic?.tags || []).map(tag => EXEMPTION_LABELS.get(typeof tag === "string" ? tag : tag.name)).filter(Boolean));
  return labels.size === 1 ? labels.values().next().value : null;
}

export function listingTitleDetails(topic, settings, site) {
  const id = Number(topic.category_id || topic.category?.id);
  const visibility = id > 0 && id === Number(site?.svdex_private_offerings_category_id) ? "Private"
    : (id > 0 && id === Number(settings.svdex_public_offerings_category_id)) || isInterestCategory(topic.category) ? "Public" : null;
  const exemption = topic.svdex_listing && offeringExemption(topic);
  return [visibility, exemption].filter(Boolean).join(" · ");
}

export function termsText({ primary, secondary }) {
  return [primary, secondary].filter(Boolean).join(" · ");
}

export function topicTermsPreview(topic, { includeExemption = false } = {}) {
  if (!topic.svdex_listing) return "";
  const terms = offeringTerms(topic.svdex_listing, topic.title);
  const exemption = includeExemption ? offeringExemption(topic) : null;
  return [terms.primary, terms.secondary, exemption].filter(Boolean).join(" · ");
}
