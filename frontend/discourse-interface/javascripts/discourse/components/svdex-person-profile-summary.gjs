import PersonAffiliations from "./svdex-person-affiliations.gjs";
import DiscoveriesSummary from "./svdex-discoveries-summary.gjs";

export default <template>
  <div class="svdex-person-article">
    <PersonAffiliations @entries={{@data.person.organizations}} @pastEntries={{@data.person.past_affiliation_entries}}
      @pastNames={{@data.person.past_affiliations}} />
    <DiscoveriesSummary @credit={{@data.discovery}} @attributionOnly={{true}} />
  </div>
</template>;
