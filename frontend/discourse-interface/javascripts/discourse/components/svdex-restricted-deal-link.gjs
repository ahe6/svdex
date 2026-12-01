export default <template>
  <a class="svdex-restricted-deal-link" href="/private-offerings" aria-label={{@label}}>
    <span class="svdex-restricted-deal-preview" aria-hidden="true"></span>
    <span class="svdex-restricted-deal-copy">
      <span class="svdex-restricted-deal-name" aria-hidden="true"></span>
      <span>{{if @text @text "Request access"}}</span>
    </span>
  </a>
</template>;
