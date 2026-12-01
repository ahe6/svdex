import { shortDate } from "discourse/lib/formatter";

export default <template>
  <li class="svdex-deal-list-row">
    <a class="svdex-deal-list-row__title" href={{@url}}>{{@title}}</a>
    {{#if @date}}
      <time datetime={{@date}}>{{shortDate @date}}</time>
    {{/if}}
    {{#if @summary}}
      <div class="svdex-secondary-class svdex-deal-list-row__summary">{{@summary}}</div>
    {{/if}}
  </li>
</template>;
