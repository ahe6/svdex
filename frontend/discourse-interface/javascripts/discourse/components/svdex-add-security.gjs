import Component from "@glimmer/component";
import { fn, get, hash } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import { ajax } from "discourse/lib/ajax";
import DiscourseURL from "discourse/lib/url";
import Category from "discourse/models/category";
import ComboBox from "discourse/select-kit/components/combo-box";
import MiniTagChooser from "discourse/select-kit/components/mini-tag-chooser";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DModalCancel from "discourse/ui-kit/d-modal-cancel";
import { DEAL_TYPES, LISTING_FIELDS } from "./svdex-listing-fields.gjs";
import { INSTRUMENTS, inferredInstrument, instrumentAllowsField } from "../lib/svdex-offering-instruments";
import { offeringDetailUrl } from "../lib/svdex-securities-urls";

const ListingInput = <template>
  <div class="control-group">
    <label for={{@field.key}}>{{@field.name}}</label>
    <input
      id={{@field.key}}
      type={{or @field.type "text"}}
      value={{@value}}
      maxlength={{@field.max}}
      min={{@field.min}}
      max={{@field.limit}}
      step={{@field.step}}
      placeholder={{@field.hint}}
      {{on "input" (fn @onChange @field.key)}}
    />
  </div>
</template>;

const SUMMARY = { ...LISTING_FIELDS.find(field => field.key === "svdex_summary"), hint: "A short introduction to this offering" };
const OPTIONAL_FIELDS = LISTING_FIELDS.filter(field => field.key !== SUMMARY.key);

class AddSecurityModal extends Component {
  @service site;
  @service siteSettings;
  @tracked categoryId = this.args.model.category.id;
  @tracked dealType = this.args.model.dealType;
  @tracked title = "";
  @tracked description = "";
  @tracked selectedInstrument;
  @tracked tags = this.args.model.tags;
  @tracked values = {};
  @tracked saving = false;
  @tracked enqueued = false;
  @tracked error;

  summary = SUMMARY;
  dealTypes = DEAL_TYPES;
  instruments = INSTRUMENTS;

  get category() { return this.args.model.categories.find(category => category.id === this.categoryId); }
  get instrument() { return this.selectedInstrument ?? inferredInstrument({}, this.title); }
  get fields() { return OPTIONAL_FIELDS.filter(field => instrumentAllowsField(this.instrument, field.key.replace(/^svdex_/, ""))); }
  get summaryText() { return this.values[this.summary.key]?.trim(); }
  get multipleAudiences() { return this.args.model.categories.length > 1; }
  get privateListing() { return this.category?.privateListing; }

  @action changeCategory(id) {
    this.categoryId = id;
    this.tags = [];
  }
  @action changeDealType(value) { this.dealType = value; }
  @action changeInstrument(value) { this.selectedInstrument = value; }
  @action changeTags(value) { this.tags = value; }
  @action changeTitle(event) { this.title = event.target.value; }
  @action changeDescription(event) { this.description = event.target.value; }
  @action changeField(key, event) { this.values = { ...this.values, [key]: event.target.value }; }

  @action async submit(event) {
    event.preventDefault();
    if (this.saving || this.enqueued || !this.category) return;

    this.saving = true;
    this.error = null;
    try {
      const fields = Object.fromEntries([this.summary, ...this.fields]
        .map(({ key }) => [key, this.values[key]?.trim()])
        .filter(([, value]) => value));
      // Use the native creation and review pipeline with a separate draft key.
      const data = {
        title: this.title.trim(),
        raw: this.description.trim() || this.summaryText,
        category: this.categoryId,
        archetype: "regular",
        tags: this.tags,
        draft_key: "svdex_new_offering",
        nested_post: true,
        svdex_deal_type: this.dealType,
        svdex_instrument_type: this.instrument,
        ...fields,
      };
      const response = await ajax("/posts.json", { type: "POST", contentType: "application/json", data: JSON.stringify(data) });
      if (response.action === "enqueued") {
        this.enqueued = true;
      } else if (response.post?.topic_id) {
        this.args.closeModal();
        DiscourseURL.routeTo(offeringDetailUrl(response.post.topic_id));
      } else {
        this.error = "Could not confirm that your offering was added.";
      }
    } catch (error) {
      this.error = error.jqXHR?.responseJSON?.errors?.join(" ") || "Could not add your offering. Try again.";
    } finally {
      this.saving = false;
    }
  }

  <template>
    <DModal @tagName="form" @title={{@model.title}} @closeModal={{@closeModal}}
      class="svdex-record-form svdex-add-security" {{on "submit" this.submit}}>
      <:body>
        {{#if this.enqueued}}
          <p role="status">Your offering was submitted for review.</p>
        {{else}}
          <p class="svdex-form-description">
            {{if this.privateListing
              "Private offerings require a staff-reviewed 506(b) exemption and are visible to approved members."
              "Public listings require a staff-reviewed 506(c) exemption. Share only information you’re authorized to disclose."}}
          </p>
          {{#if this.error}}<p class="alert alert-error" role="alert">{{this.error}}</p>{{/if}}
          <div class="control-group">
            <label for="svdex-security-title">Offering name</label>
            <input id="svdex-security-title" type="text" value={{this.title}} required placeholder="Company name — Round or security"
              minlength={{this.siteSettings.min_topic_title_length}} maxlength={{this.siteSettings.max_topic_title_length}}
              {{on "input" this.changeTitle}} />
          </div>
          {{#if this.multipleAudiences}}
            <div class="control-group">
              <label for="svdex-security-audience">Audience</label>
              <ComboBox @id="svdex-security-audience" @content={{@model.categories}} @value={{this.categoryId}}
                @onChange={{this.changeCategory}} @options={{hash headerAriaLabel="Audience" filterable=false}} />
            </div>
          {{/if}}
          <div class="svdex-security-form-fields">
            <div class="control-group">
              <label for="svdex-security-deal-type">Deal type</label>
              <ComboBox @id="svdex-security-deal-type" @content={{this.dealTypes}} @value={{this.dealType}}
                @onChange={{this.changeDealType}} @options={{hash headerAriaLabel="Deal type" filterable=false}} />
            </div>
            <div class="control-group">
              <label for="svdex-security-instrument">Instrument</label>
              <ComboBox @id="svdex-security-instrument" @content={{this.instruments}} @value={{this.instrument}}
                @onChange={{this.changeInstrument}} @options={{hash translatedNone="Choose instrument" headerAriaLabel="Instrument" filterable=false}} />
            </div>
          </div>
          <ListingInput @field={{this.summary}} @value={{get this.values this.summary.key}} @onChange={{this.changeField}} />
          <div class="control-group">
            <label for="svdex-security-description">Additional information</label>
            <textarea id="svdex-security-description" rows="4" required={{not this.summaryText}} value={{this.description}}
              minlength={{this.siteSettings.min_first_post_length}} maxlength={{this.siteSettings.max_post_length}}
              placeholder="Details about the offering, with links to materials if available"
              {{on "input" this.changeDescription}}></textarea>
          </div>
          {{#if this.site.can_tag_topics}}
            <div class="control-group">
              <label for="svdex-security-tags">Tags</label>
              <MiniTagChooser @id="svdex-security-tags" @value={{this.tags}} @onChange={{this.changeTags}}
                @options={{hash categoryId=this.categoryId minimum=this.category.minimumRequiredTags headerAriaLabel="Tags" prioritizeRecentTags=true}} />
            </div>
          {{/if}}
          <details class="svdex-add-security-terms">
            <summary>Financial terms</summary>
            <div class="svdex-security-form-fields">
              {{#each this.fields key="key" as |field|}}
                <ListingInput @field={{field}} @value={{get this.values field.key}} @onChange={{this.changeField}} />
              {{/each}}
            </div>
          </details>
        {{/if}}
      </:body>
      <:footer>
        {{#if this.enqueued}}
          <DButton class="btn-primary" @translatedLabel="Done" @action={{@closeModal}} />
        {{else}}
          <DButton class="btn-primary" @type="submit" @translatedLabel={{@model.title}} @disabled={{this.saving}} />
          <DModalCancel @close={{@closeModal}} />
        {{/if}}
      </:footer>
    </DModal>
  </template>
}

export function openAddSecurity({ currentUser, modal, settings, site }, { category, tag, secondary }) {
  if (!currentUser) return DiscourseURL.routeTo("/login");

  const categories = [
    { id: Number(settings.svdex_public_offerings_category_id), name: "Public" },
    { id: Number(site.svdex_private_offerings_category_id), name: "Private", privateListing: true },
  ].flatMap(audience => {
    const target = audience.id > 0 ? Category.findById(audience.id) : null;
    return target?.canCreateTopic ? [{ ...audience, minimumRequiredTags: target.minimum_required_tags }] : [];
  });
  const selected = Number(category?.id) === Number(settings.svdex_listings_category_id)
    ? categories[0]
    : categories.find(audience => audience.id === Number(category?.id));
  if (!selected) return DiscourseURL.routeTo("/private-offerings");

  const tags = site.can_tag_topics && Number(tag?.id) > 0 && tag.name ? [{ id: tag.id, name: tag.name }] : [];
  return modal.show(AddSecurityModal, { model: {
    category: selected,
    categories,
    tags,
    title: secondary ? "Add secondary" : "Add security",
    dealType: secondary ? "secondary" : "offering",
  } });
}
