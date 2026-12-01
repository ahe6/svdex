import IndependentCompany from "../components/svdex-independent-company.gjs";
import OfferingWorkspaceNav from "../components/svdex-offering-workspace-nav.gjs";
import IssuerFunds from "../components/svdex-issuer-funds.gjs";
import IssuerPeople from "../components/svdex-issuer-people.gjs";
import IssuerUpdates from "../components/svdex-issuer-updates.gjs";
import SecuritiesDirectory from "../components/svdex-securities-directory.gjs";

export default <template>
  <OfferingWorkspaceNav @company={{@model}} />
  {{#if (eq @controller.view "offerings")}}
    <div class="svdex-section"><SecuritiesDirectory @list={{@model.topicList}} @scoped={{true}} /></div>
  {{else if (eq @controller.view "funds")}}
    <IssuerFunds @organizationId={{@model.profile.id}} />
  {{else if (eq @controller.view "updates")}}
    <IssuerUpdates @list={{@model.topicList}} />
  {{else if (eq @controller.view "people")}}
    <IssuerPeople @organizationId={{@model.profile.id}} />
  {{else}}
    <IndependentCompany @model={{@model}} />
  {{/if}}
</template>;
