import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import FilterFacet from "./svdex-filter-facet.gjs";

export default class EventLocationFilter extends Component {
  @service router;
  @tracked locations = [];
  @tracked failed = false;

  get value() { return this.router.currentRoute?.queryParams.svdex_event_location; }
  get choices() {
    const locations = new Set(this.locations);
    if (this.value) locations.add(this.value);
    return Array.from(locations, name => ({ id: name, name }));
  }

  @action async load() {
    this.failed = false;
    try {
      const { locations } = await ajax("/listings/event-locations.json");
      if (!this.isDestroying) this.locations = locations;
    } catch {
      if (!this.isDestroying) this.failed = true;
    }
  }

  @action change(value) {
    const url = new URL(this.router.currentURL, window.location.origin);
    url.searchParams.delete("page");
    if (value) url.searchParams.set("svdex_event_location", value);
    else url.searchParams.delete("svdex_event_location");
    return this.router.transitionTo(url.pathname + url.search);
  }

  <template>
    <div {{didInsert this.load}}>
      {{#if this.failed}}
        <DButton class="btn-flat" @translatedLabel="Retry loading locations" @action={{this.load}} />
      {{else}}
        <FilterFacet @label="Location" @choices={{this.choices}} @value={{this.value}} @onChange={{this.change}}
          @dropdown={{true}} @filterable={{true}} />
      {{/if}}
    </div>
  </template>
}
