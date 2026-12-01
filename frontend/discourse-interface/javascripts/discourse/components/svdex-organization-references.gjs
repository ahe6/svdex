import Component from "@glimmer/component";
export default class OrganizationReferences extends Component {
  get showRoles() { return this.args.showRoles !== false; }
  get entries() { return this.args.limit ? (this.args.entries || []).slice(0, this.args.limit) : this.args.entries; }
  get lastIndex() { return (this.entries?.length || 0) - 1; }
  get extra() { return Math.max(0, (this.args.entries?.length || 0) - (this.args.limit || Infinity)); }
  <template>
    {{#each this.entries as |entry index|}}
      <span class="svdex-organization-reference" title={{entry.role}}>{{#if entry.url}}<a href={{entry.url}}>{{entry.name}}</a>{{else}}{{entry.name}}{{/if}}{{#if this.showRoles}}{{#if entry.role}} <span class="svdex-organization-reference__role">({{entry.role}})</span>{{/if}}{{/if}}{{#if (and @commaSeparated (not (eq index this.lastIndex)))}},{{/if}}</span>
    {{else}}—{{/each}}
    {{#if this.extra}}<a href={{@profileUrl}}>+{{this.extra}}</a>{{/if}}
  </template>
}
