import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { COMPANY_FILTER_KEYS, COMPANY_STAGE_PRESETS, sectorLabel } from "../lib/svdex-company-filters";
import UsersController from "discourse/controllers/users";

export default class CompaniesController extends UsersController {
  @tracked kind = "all";
  @tracked svdex_sector = null;
  @tracked svdex_funding = null;
  @tracked svdex_valuation = null;
  @tracked svdex_stage = null;
  @tracked svdex_strategy = null;
  @tracked svdex_location = null;
  @tracked svdex_open = null;
  @tracked svdex_type = null;
  @tracked svdex_aum = null;
  @tracked svdex_buy_interest = null;
  @tracked svdex_sell_interest = null;
  @tracked svdex_affiliation = null;
  @tracked svdex_manager = null;
  get screener() { return true; }
  get isFund() { return this.kind === "funds" || this.svdex_type === "fund"; }
  queryParams = ["kind","period", "order", "asc", "name", "group", "exclude_usernames", "exclude_groups", ...COMPANY_FILTER_KEYS];
  get emptyMessage() {
    const noun = this.isFund ? "funds" : "companies";
    return this.hasCompanyFilters ? `No ${noun} match these filters.` : this.name ? `No ${noun} match your search.` : `No ${noun} to show.`;
  }
  get searchLabel() { return this.searchTitle; }
  get searchTitle() { return this.isFund ? "Search funds" : "Search companies"; }
  get identityKey() { return this.isFund ? "svdex.company.fund" : "svdex.company.company"; }
  @action changeKind(kind) { this.set("kind", kind); }
  @action refreshInterest() { return this.loadUsers(); }
  get showGroupFilter() { return false; }
  get sectors() { return (this.model?.get?.("resultSetMeta.sectors") || []).map(tag => ({ ...tag, name: sectorLabel(tag.name) })); }
  get stages() {
    const presets = this.screener ? COMPANY_STAGE_PRESETS.map(([stage]) => stage) : [];
    const stages = new Set([...presets, ...(this.model?.get?.("resultSetMeta.stages") || [])]);
    if (this.svdex_stage && this.svdex_stage !== "undisclosed") stages.add(this.svdex_stage);
    return Array.from(stages, name => ({ id: name, name })).concat({ id: "undisclosed", name: "Undisclosed" });
  }
  get strategies() { return (this.model?.get?.("resultSetMeta.strategies") || []).map(name => ({ id: name, name })).concat({ id: "undisclosed", name: "Undisclosed" }); }
  get locations() { return (this.model?.get?.("resultSetMeta.locations") || []).map(name => ({ id: name, name })).concat({ id: "undisclosed", name: "Undisclosed" }); }
  get hasDirectoryFilters() { return Boolean(this.name) || this.hasCompanyFilters; }
  get resetDirectoryLabel() { return this.name ? (this.hasCompanyFilters ? "Clear search and filters" : "Clear search") : "Clear filters"; }
  @action resetDirectoryFilters() {
    this.clearCompanyFilters();
    this.onUsernameFilterChanged("");
  }
  get hasCompanyFilters() { return COMPANY_FILTER_KEYS.some(key => Boolean(this[key])); }
  @action changeCompanyFilter(key, value) {
    if (COMPANY_FILTER_KEYS.includes(key)) this.set(key, value || null);
  }
  loadGroups() { return Promise.resolve(); }
  loadUsers(params = null) {
    const query = params || this.params || {};
    query.svdex_company_directory = true;
    if (this.screener) query.svdex_screener = "1";
    return super.loadUsers(query);
  }
  @action applyCompanyFilters(values) {
    this.setProperties(Object.fromEntries(COMPANY_FILTER_KEYS.map(key => [key, values[key] || null])));
  }
  @action clearCompanyFilters() { this.applyCompanyFilters({}); }
}
