import DealWorkspace from "../components/svdex-deal-workspace.gjs";

export default <template>
  <DealWorkspace @section={{@controller.section}} @scope={{@controller.svdex_type}} />
</template>;
