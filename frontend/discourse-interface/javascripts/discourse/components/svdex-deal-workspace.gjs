import Component from "@glimmer/component";
import { service } from "@ember/service";
import bodyClass from "discourse/helpers/body-class";
import DealRecords from "./svdex-deal-records.gjs";
import CompanyTabs from "./svdex-securities-tabs.gjs";

const sections = [
  { key: "bids", label: "Bids" },
  { key: "asks", label: "Asks" },
  { key: "offerings", label: "Offerings" },
];

export default class DealWorkspace extends Component {
  @service site;
  get selected() { return sections.find(section => section.key === this.args.section); }
  get visibleSections() { return this.selected ? [this.selected] : sections; }

  <template>
    {{bodyClass "svdex-my-listings-page"}}
    <section class="container svdex-my-listings">
      {{#unless this.selected}}<h1 class="sr-only">My Listings</h1>{{/unless}}
      {{#if (or (not this.selected) this.site.desktopView)}}
        <div class="svdex-owned-toolbar"><CompanyTabs @owned={{true}} @mobile={{true}} /></div>
      {{/if}}
      {{#each this.visibleSections key="key" as |section|}}
        <DealRecords @view={{section.key}} @label={{section.label}} @scope={{@scope}} @full={{this.selected}} />
      {{/each}}
    </section>
  </template>
}
