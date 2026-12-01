import ListingFilters from "./svdex-mobile-filters.gjs";

export default <template>
  <div class="svdex-quick-filters svdex-quick-listing {{if @offering 'svdex-quick-offerings' 'svdex-quick-events'}}">
    {{#if @offering}}<ListingFilters @outletArgs={{@outletArgs}} @quickToolbar={{true}} />{{/if}}
  </div>
</template>;
