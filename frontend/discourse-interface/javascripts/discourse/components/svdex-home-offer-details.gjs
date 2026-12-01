export const OfferingTermDetails = <template>
  <div class="svdex-offering-terms" ...attributes>
    <div class={{if @terms.missing "svdex-offering-terms__primary svdex-offering-terms__primary--missing" "svdex-offering-terms__primary"}}>{{@terms.primary}}</div>
    {{#if @terms.secondary}}
      <div class="svdex-offering-terms__secondary">{{@terms.secondary}}</div>
    {{/if}}
    {{#if @showProgress}}<progress class="svdex-offering-terms__progress" max="100" value={{@terms.progress}} aria-label={{@terms.secondary}}></progress>{{/if}}
  </div>
</template>;
