import DModal from "discourse/ui-kit/d-modal";
import DButton from "discourse/ui-kit/d-button";
import CompanyFilterFields from "./svdex-company-filter-fields.gjs";

export default <template>
  <DModal @title="Filters" @closeModal={{@closeModal}} class="svdex-company-filters-modal">
    <:body>
      <div class="svdex-filter-groups">
        <CompanyFilterFields @controller={{@model}} />
      </div>
    </:body>
    <:footer>
      <DButton @translatedLabel="Done" @action={{@closeModal}} class="btn-primary" />
    </:footer>
  </DModal>
</template>;
