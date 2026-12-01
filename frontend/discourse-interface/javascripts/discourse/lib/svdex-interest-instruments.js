export const INTEREST_INSTRUMENTS = [
  { id: "equity", name: "Equity" },
  { id: "debt", name: "Debt" },
  { id: "safe", name: "SAFE" },
  { id: "convertible_note", name: "Convertible note" },
  { id: "warrant", name: "Warrant" },
  { id: "fund_interest", name: "Fund interest" },
  { id: "asset", name: "Asset-specific interest" },
  { id: "other", name: "Other" },
];

export function interestInstrumentName(id) {
  return INTEREST_INSTRUMENTS.find(type => type.id === id)?.name;
}

export function interestInstrumentNames(ids = []) {
  return INTEREST_INSTRUMENTS.filter(type => ids.includes(type.id)).map(type => type.name).join(", ");
}
