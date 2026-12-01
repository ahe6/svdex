import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { hash } from "@ember/helper";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import TagChooser from "discourse/select-kit/components/tag-chooser";
import DButton from "discourse/ui-kit/d-button";
import { sectorLabel } from "../lib/svdex-company-filters";
import { dealFilterPath, dealFilters, EXEMPTIONS, sameDealFilters, VALUATIONS } from "../lib/svdex-deal-filters";
import { INSTRUMENTS } from "../lib/svdex-offering-instruments";
import FilterFacet from "./svdex-filter-facet.gjs";
import FilterGroup from "./svdex-filter-group.gjs";

export default class DealFilters extends Component {
  @service router;
  @service siteSettings;
  @tracked pending;
  @tracked sectorTags = [];
  @tracked sectorLoadFailed = false;
  securityChoices = INSTRUMENTS;
  valuationChoices = VALUATIONS;
  exemptionChoices = EXEMPTIONS;
  entityChoices = [{ id: "fund", name: "Fund vehicle" }];

  constructor() {
    super(...arguments);
    if (this.siteSettings.tagging_enabled) this.loadSectors();
  }

  get filters() { return this.pending || dealFilters(this.router.currentURL || "", this.args.context); }
  get sector() { return this.filters.tags.find(tag => this.sectorTags.includes(tag)); }
  get sectorChoices() {
    return this.sectorTags.map(tag => ({ id: tag, name: sectorLabel(tag) }));
  }
  get generalTags() { return this.filters.tags.filter(tag => !this.sectorTags.includes(tag)); }

  @action async loadSectors() {
    this.sectorLoadFailed = false;
    try {
      const data = await ajax("/tag_groups/filter/search.json", { data: { names: ["Sectors"], limit: 1 } });
      if (!this.isDestroying && !this.isDestroyed) {
        this.sectorTags = data.results.find(group => group.name === "Sectors")?.tags.map(tag => tag.name) || [];
      }
    } catch {
      if (!this.isDestroying && !this.isDestroyed) this.sectorLoadFailed = true;
    }
  }

  update(changes) {
    const current = this.filters;
    const filters = { ...current, ...changes };
    if (sameDealFilters(current, filters)) return;
    this.pending = filters;
    const path = dealFilterPath(this.router.currentURL, this.args.context, filters);
    const settled = () => {
      if (!this.isDestroying && this.pending === filters) this.pending = null;
    };
    this.router.transitionTo(path).then(settled, settled);
  }

  @action changeSecurity(security) { this.update({ security }); }
  @action changeValuation(valuation) { this.update({ valuation }); }
  @action changeExemption(exemption) { this.update({ exemption }); }
  @action changeEntity(type) { this.update({ type, affiliation: "", manager: "" }); }
  @action clearManager() { this.update({ manager: "" }); }
  @action changeSector(sector) {
    this.update({ tags: sector ? [...this.generalTags, sector] : this.generalTags, noTags: sector ? false : this.filters.noTags });
  }
  @action changeTags(items = []) {
    const tags = items.map(item => item.name || item);
    const sectors = this.filters.tags.filter(tag => this.sectorTags.includes(tag));
    this.update({ tags: [...sectors, ...tags], noTags: false });
  }
  @action changeNoTags(event) {
    const noTags = event.target.checked;
    this.update({ tags: noTags ? [] : this.filters.tags, noTags });
  }

  <template>
    <div class="svdex-filter-groups svdex-deal-filters">
      <FilterFacet @label="Entity type" @choices={{this.entityChoices}} @value={{this.filters.type}} @onChange={{this.changeEntity}} />
      {{#if (eq this.filters.type "fund")}}
        {{#if this.filters.manager}}
          <FilterGroup @label="Fund manager"><DButton class="btn-flat" @icon="xmark" @translatedLabel="Show all managers" @action={{this.clearManager}} /></FilterGroup>
        {{/if}}
      {{/if}}
      <FilterFacet @label="Post-money valuation (USD)" @choices={{this.valuationChoices}} @value={{this.filters.valuation}} @onChange={{this.changeValuation}} />
      <FilterFacet @label="Security type" @choices={{this.securityChoices}} @value={{this.filters.security}} @onChange={{this.changeSecurity}} />
      {{#unless (eq this.router.currentRoute.queryParams.svdex_deal_type "secondary")}}
        <FilterFacet @label="Exemption" @choices={{this.exemptionChoices}} @value={{this.filters.exemption}} @onChange={{this.changeExemption}} />
      {{/unless}}
      {{#if this.siteSettings.tagging_enabled}}
        {{#if this.sectorLoadFailed}}
          <FilterGroup @label="Sector">
            <DButton class="btn-link" @translatedLabel="Retry loading sectors" @action={{this.loadSectors}} />
          </FilterGroup>
        {{else}}
          <FilterFacet @label="Sector" @choices={{this.sectorChoices}} @value={{this.sector}}
            @onChange={{this.changeSector}} @filterable={{true}} />
        {{/if}}
      {{/if}}
      {{#if this.siteSettings.tagging_enabled}}
        <FilterGroup @label="Tags">
          <TagChooser @categoryId={{@context.category.id}} @tags={{this.generalTags}} @onChange={{this.changeTags}}
            @blockedTags={{this.sectorTags}} @allowCreate={{false}} @everyTag={{true}} @unlimitedTagCount={{true}}
            @options={{hash translatedNone="Choose tags" headerAriaLabel="Tags" closeOnChange=true}} />
          <label class="svdex-filter-checkbox">
            <input type="checkbox" checked={{this.filters.noTags}} {{on "change" this.changeNoTags}} />
            <span>No tags</span>
          </label>
        </FilterGroup>
      {{/if}}
    </div>
  </template>
}
