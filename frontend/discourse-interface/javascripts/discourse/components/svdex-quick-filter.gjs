import { hash } from "@ember/helper";
import ComboBox from "discourse/select-kit/components/combo-box";
import TagDropHeader from "discourse/select-kit/components/tag-drop/tag-drop-header";

export default <template>
  <ComboBox class="tag-drop svdex-quick-filter"
    @content={{@choices}} @value={{@value}} @onChange={{@onChange}}
    @options={{hash
      translatedNone=(if @placeholder @placeholder @label)
      headerAriaLabel=@label
      filterable=@filterable
      clearable=(unless @required true)
      caretDownIcon="angle-right"
      caretUpIcon="angle-down"
      headerComponent=TagDropHeader
    }} />
</template>;
