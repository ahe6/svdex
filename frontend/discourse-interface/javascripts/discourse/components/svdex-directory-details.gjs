import { concat } from "@ember/helper";
import DMenu from "discourse/float-kit/components/d-menu";

export default <template>
  <DMenu class="btn-flat svdex-directory-compact-details"
    @icon="angle-down" @title="Details" @ariaLabel={{concat "Details for " @name}}>
    <div class="svdex-affiliation-popover">
      <h3>{{@name}}</h3>
      <dl class="svdex-directory-compact-facts">{{yield}}</dl>
    </div>
  </DMenu>
</template>;
