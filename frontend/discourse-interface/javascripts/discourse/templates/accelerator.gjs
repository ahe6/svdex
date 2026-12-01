import { LinkTo } from "@ember/routing";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import AcceleratorApplication from "../components/svdex-accelerator-application.gjs";

export default <template>
  <section class="container svdex-programs">
    <LinkTo @route="programs" class="svdex-program-return">{{dIcon "arrow-left"}} Programs</LinkTo>
    <h1>SVX Accelerator</h1>
    <p>Tell us what you’re building, who it’s for, and what you’ve learned from customers so far. Pick one next milestone and explain where you’d like help.</p>
    <AcceleratorApplication />
  </section>
</template>;
