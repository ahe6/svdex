import { LinkTo } from "@ember/routing";
import dIcon from "discourse/ui-kit/helpers/d-icon";

export default <template>
  <section class="container svdex-programs">
    <h1>Programs</h1>
    <LinkTo @route="accelerator" class="svdex-program-card">
      <span class="svdex-program-card__icon">{{dIcon "rocket"}}</span>
      <div class="svdex-program-card__text">
        <h2>SVX Accelerator</h2>
        <p>For early-stage founders working on their first customers, product milestones, or financing plans.</p>
      </div>
      <span class="svdex-program-card__arrow">{{dIcon "arrow-right"}}</span>
    </LinkTo>
  </section>
</template>;
