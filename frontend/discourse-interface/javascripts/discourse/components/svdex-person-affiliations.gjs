import Component from "@glimmer/component";

export default class PersonAffiliations extends Component {
  get affiliations() { return this.args.entries || this.args.outletArgs?.user?.svdex_affiliations || []; }
  get pastAffiliations() {
    const names = this.args.pastNames || this.args.outletArgs?.user?.svdex_past_affiliations || [];
    return this.args.pastEntries || names.map(name => ({ name }));
  }
  get history() {
    return [...this.affiliations.map(organization => ({ ...organization, current: true })), ...this.pastAffiliations];
  }

  <template>
    <div class="svdex-person-career">
      {{#if this.history.length}}
        <section class="svdex-affiliations-summary" aria-label="Affiliations">
          <h2>Affiliations</h2>
          <ul>
            {{#each this.history as |organization|}}
              <li>
                {{#if organization.url}}<a href={{organization.url}}>{{organization.name}}</a>{{else}}{{organization.name}}{{/if}}
                {{#if organization.role}}<span> · {{organization.role}}</span>{{/if}}
                {{#if organization.current}}<span class="svdex-current-affiliation"> · Current</span>{{/if}}
              </li>
            {{/each}}
          </ul>
        </section>
      {{/if}}
    </div>
  </template>
}
