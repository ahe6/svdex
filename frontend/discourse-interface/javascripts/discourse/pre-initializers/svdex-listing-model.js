import { inferredInstrument } from "../lib/svdex-offering-instruments";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import { withPluginApi } from "discourse/lib/plugin-api";
import Composer from "discourse/models/composer";

const FIELDS = ["svdex_deal_type", "svdex_instrument_type", "svdex_summary", "svdex_terms", "svdex_offering_size", "svdex_minimum", "svdex_post_money_valuation_usd", "svdex_interest_rate", "svdex_funds_raised", "svdex_total_funding", "svdex_valuation_cap", "svdex_conversion_discount", "svdex_strike_price", "svdex_expiration"];
const PROPERTIES = ["svdexDealTypeForSave", "svdexInstrumentForSave", "svdexSummaryForSave", "svdexTermsForSave", "svdexSizeForSave", "svdexMinimumForSave", "svdexValuationForSave", "svdexInterestForSave", "svdexFundsRaisedForSave", "svdexTotalFundingForSave", "svdexCapForSave", "svdexDiscountForSave", "svdexStrikeForSave", "svdexExpirationForSave"];

function storedValue(model, key) {
  return model.topic?.svdex_listing?.[key.replace("svdex_", "")];
}

function initialValue(model, key) {
  return storedValue(model, key) || (key === "svdex_deal_type" ? model.svdex_initial_deal_type : undefined) || "";
}

export default {
  name: "svdex-listing-model",
  before: "inject-discourse-objects",
  initialize() {
    withPluginApi(api => {
      if (api.container.lookup("service:site-settings").svdex_listings_category_id === undefined) return;
      const site = api.container.lookup("service:site");
      api.addModelGetter("composer", "isSvdexListing", function () {
        return this.topicFirstPost && !this.privateMessage && isOfferingCategory(this.categoryId, this.siteSettings, site);
      });
      // Composer scope is a draft-only UI preference, never topic metadata.
      api.addModelField("composer", "svdex_category_scope");
      api.serializeToDraft("svdex_category_scope");
      api.addModelField("composer", "svdex_initial_deal_type");
      FIELDS.forEach((key, index) => {
        api.addModelField("composer", key);
        api.addModelGetter("composer", PROPERTIES[index], function () {
          if (!this.isSvdexListing) return;
          if (key === "svdex_instrument_type") return this[key] || inferredInstrument(this.topic?.svdex_listing || {}, this.title || this.topic?.title || "");
          return this[key] ?? storedValue(this, key) ?? "";
        });
        api.serializeOnCreate(key, PROPERTIES[index]);
        api.serializeToDraft(key);
        Composer.serializeOnUpdate(key, PROPERTIES[index]);
      });
      api.addModelGetter("composer", "canSaveDraft", function () {
        if (this.action === Composer.ADD_TRANSLATION || this.draftSaving || this.disableDrafts) return false;
        const listingContent = this.isSvdexListing && FIELDS.some(key =>
          Boolean(this[key]?.trim()) && !(key === "svdex_deal_type" && this[key] === this.svdex_initial_deal_type));
        return Boolean(listingContent || (this.canEditTitle ? (this.title || this.reply) : this.reply));
      });
      api.addModelGetter("composer", "anyDirty", function () {
        return this.replyDirty || (this.canEditTitle && this.titleDirty) || this.hasMetaData ||
          (this.isSvdexListing && FIELDS.some(key => this[key] !== undefined && this[key] !== initialValue(this, key)));
      });
    });
  },
};
