import DModal from "discourse/ui-kit/d-modal";
import DealFilters from "./svdex-deal-filters.gjs";
import DealFeedSort from "./svdex-deal-feed-sort.gjs";

export default <template>
  <DModal @title="Listing filters" @closeModal={{@closeModal}} class="svdex-deal-filters-modal">
    <:body>
      <div class="svdex-filter-groups">
        <DealFeedSort @offerings={{true}} />
        <DealFilters @context={{@model}} />
      </div>
    </:body>
  </DModal>
</template>;
