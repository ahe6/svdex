import { isEventsCategory, isUpdatesFeed, ISSUER_UPDATES_LIST } from "../lib/svdex-feed-views";
import { interestSide, isInterestCategory } from "../lib/svdex-interest-topics";
import CatalogOverviewRow, {
  CatalogTitleDetails,
  CatalogOverviewLogo,
  CatalogOverviewPreview,
  CatalogOverviewTerms,
} from "../components/svdex-catalog-overview-row.gjs";
import moment from "moment";
import PostEventBuilder from "discourse/plugins/discourse-events/discourse/components/modal/post-event-builder";
import DiscoursePostEventEvent from "discourse/plugins/discourse-events/discourse/models/discourse-post-event-event";
import { needsEventBuilder } from "../lib/svdex-new-event";
import { trustHTML } from "@ember/template";
import { wantsNewWindow } from "discourse/lib/intercept-click";
import { categoryBadgeHTML } from "discourse/ui-kit/helpers/d-category-link";
import ListingHomePreview from "../components/svdex-listing-home-preview.gjs";
import ListingOverview from "../components/svdex-listing-overview.gjs";
import PostBid from "../components/svdex-post-bid.gjs";
import ListingContact from "../components/svdex-listing-contact.gjs";
import { CatalogTopicProposalAction } from "../components/svdex-catalog-proposal.gjs";
import { isOfferingCategory, composerCategoryScope, composerCategoryChoices } from "../lib/svdex-offering-categories";
import OfferingMobileCard from "../components/svdex-offering-mobile-card.gjs";
import {
  EventDateCell, EventDateHeader, EventLocationCell, EventLocationHeader, EventGoingCell, EventGoingHeader,
  EventPosterBeforeLink,
} from "../components/svdex-event-list-columns.gjs";
import ListingFields from "../components/svdex-listing-fields.gjs";
import OfferingsEmptyState from "../components/svdex-offerings-empty-state.gjs";
import TopicStaffActions from "../components/svdex-topic-staff-actions.gjs";

const compactListContexts = new Set(["discovery", "suggested", "group-activity", "user-activity"]);
const composerScopeNames = new Set(["offerings", "community", "unrestricted"]);

export default function registerOfferingTopics(api, { settings, router, site }) {
  const eventList = context => context.listContext === "discovery" && isEventsCategory(context.category, settings);
  const compactList = context => compactListContexts.has(context.listContext) &&
    !/PrivateMessages|group\.messages/.test(router.currentRouteName || "") &&
    !(context.listContext === "discovery" && isUpdatesFeed({ routeName: router.currentRouteName, query: router.currentRoute?.queryParams }));
  const composerScopes = new WeakMap();
  const scopeFor = categoryId => composerCategoryScope(categoryId, settings, site.categories.find(category => category.slug === "discussion")?.id, router.currentURL, site);
  api.modifyClass("service:composer", Base => class extends Base {
    async openNewTopic(options = {}) {
      const currentUser = api.getCurrentUser();
      if (needsEventBuilder(options, settings, currentUser)) {
        const timezone = currentUser.user_option?.timezone || moment.tz.guess();
        const start = moment.tz(moment(), timezone).startOf("hour").add(1, "hour");
        const event = DiscoursePostEventEvent.create({ status: "public", starts_at: start, ends_at: start.clone().add(1, "hour"), timezone });
        api.container.lookup("service:modal").show(PostEventBuilder, { model: {
          event,
          toolbarEvent: { addText: body => this.openNewTopic({ ...options, body, title: event.name || options.title }) },
        } });
        return;
      }
      const originScope = scopeFor(options.category?.id);
      const query = router.currentRoute?.queryParams;
      const secondary = originScope === "offerings" && query?.svdex_view !== "directory" && query?.svdex_deal_type === "secondary";
      const previous = this.model;
      const result = await super.openNewTopic(options);
      if (this.model && (this.model !== previous || Number(this.model.categoryId) === Number(options.category?.id))) {
        const savedScope = this.model.svdex_category_scope;
        const scope = composerScopeNames.has(savedScope) ? savedScope : originScope;
        this.model.set("svdex_category_scope", scope);
        if (secondary && this.model.isSvdexListing && this.model.svdex_deal_type == null) {
          this.model.setProperties({ svdex_deal_type: "secondary", svdex_initial_deal_type: "secondary" });
        }
        composerScopes.set(this.model, scope);
      }
      return result;
    }
  });
  api.modifyClass("component:category-chooser", Base => class extends Base {
    modifySelection(content) {
      const selection = super.modifySelection(content);
      const composer = api.container.lookup("service:composer");
      const children = [Number(settings.svdex_public_offerings_category_id), Number(site.svdex_private_offerings_category_id)];
      if (this.onChange !== composer.updateCategory || !children.includes(Number(this.value))) return selection;
      const category = site.categories.find(item => Number(item.id) === Number(this.value));
      return category ? { ...selection, label: trustHTML(categoryBadgeHTML(category, { link: false, hideParent: true, allowUncategorized: true })) } : selection;
    }
  });
  // Filter only native authorized results, scoped to the originating composer.
  api.modifySelectKit("category-chooser").replaceContent((component, content) => {
    if (!component.element?.closest("#reply-control")) return content;
    const model = api.container.lookup("service:composer").model;
    const savedScope = model?.svdex_category_scope;
    const scope = composerScopes.get(model) || (composerScopeNames.has(savedScope) ? savedScope : scopeFor(model?.categoryId));
    return composerCategoryChoices(content, scope, settings, site);
  });
  api.registerValueTransformer("post-menu-buttons", ({ value: dag, context: { buttonKeys, collapsedButtons, post } }) => {
    if (post?.topic && !post.topic.isPrivateMessage) {
      dag.delete(buttonKeys.BOOKMARK);
    }
    if (post?.firstPost && !post.topic?.isPrivateMessage) {
      collapsedButtons.show(buttonKeys.SHARE);
      dag.add("svdex-topic-staff-actions", TopicStaffActions, { before: buttonKeys.REPLY });
      collapsedButtons.show("svdex-topic-staff-actions");
    }
    dag.add("svdex-bid", PostBid, { before: buttonKeys.REPLY });
    collapsedButtons.show("svdex-bid");
    dag.add("svdex-listing-contact", ListingContact, { before: buttonKeys.REPLY });
    collapsedButtons.show("svdex-listing-contact");
    dag.add("svdex-suggest-catalog", CatalogTopicProposalAction, { before: buttonKeys.REPLY });
    collapsedButtons.show("svdex-suggest-catalog");
  });
  api.registerValueTransformer("create-topic-label", ({ value, context }) => {
    if ((value === "topic.create" || value === "") && Number(context.category?.id) === Number(settings.svdex_events_category_id)) return "discourse_post_event.new_event";
    if ((value === "topic.create" || value === "") && isOfferingCategory(context.category?.id, settings, site)) return "svdex.add_offering";
    // Core uses an empty mobile label for the icon-only button. Keep its
    // accessible name while the theme preserves the same compact appearance.
    return value === "" ? "topic.create" : value;
  });
  api.modifyClass("controller:discovery/list", Base => class extends Base {
    get createTopicTargetCategory() {
      if (Number(this.model.category?.id) === Number(settings.svdex_listings_category_id)) {
        const category = site.categories.find(c => Number(c.id) === Number(settings.svdex_public_offerings_category_id));
        if (category) return category;
      }
      return super.createTopicTargetCategory;
    }
  });
  api.renderInOutlet("discovery-list-area", OfferingsEmptyState);
  api.renderInOutlet("topic-list-item", OfferingMobileCard);
  api.renderInOutlet("latest-topic-list-item-topic-poster", CatalogOverviewLogo);
  api.renderInOutlet("latest-topic-list-item-main-link-bottom-row", CatalogOverviewPreview);
  api.renderInOutlet("topic-list-after-title", CatalogTitleDetails);
  api.renderInOutlet("latest-topic-list-item-topic-stats", CatalogOverviewTerms);
  api.renderInOutlet("composer-fields", ListingFields);
  api.renderInOutlet("topic-list-before-link", EventPosterBeforeLink);
  api.renderInOutlet("topic-list-main-link-bottom", ListingHomePreview);
  api.renderAfterWrapperOutlet("post-content-cooked-html", ListingOverview);
  api.renderInOutlet("after-reviewable-queued-post-body", ListingOverview);
  api.registerValueTransformer("topic-list-columns", ({ value: columns, context }) => {
    if (eventList(context) || (!site.mobileView && compactList(context))) {
      for (const key of ["posters", "replies", "likes", "op-likes", "views", "activity"]) {
        columns.delete(key);
      }
    }
    if (eventList(context)) {
      if (!site.mobileView) {
        columns.add("svdex-event-date", { header: EventDateHeader, item: EventDateCell });
        columns.add("svdex-event-location", { header: EventLocationHeader, item: EventLocationCell });
        columns.add("svdex-event-going", { header: EventGoingHeader, item: EventGoingCell });
      }
    } else if (!site.mobileView && compactList(context)) {
      columns.replace("topic", { item: CatalogOverviewRow });
    }
    return columns;
  });
  api.registerValueTransformer("topic-list-class", ({ value, context }) => {
    // Embedded issuer updates can inherit the previous discovery category.
    if (context.listContext === ISSUER_UPDATES_LIST) return value;
    if (eventList(context)) value.push("svdex-events-topics");
    if (context.listContext === "discovery" && context.category?.slug === "discussion" && !context.category.parent_category_id) value.push("svdex-discussion-topics");
    if (!eventList(context) && compactList(context)) value.push("svdex-compact-topics");
    if (isOfferingCategory(context.category?.id, settings, site) ||
        (isInterestCategory(context.category) && interestSide(router.currentRoute?.queryParams))) value.push("svdex-deals-topics");
    if (context.listContext === "discovery" && isInterestCategory(context.category)) value.push("svdex-interest-side-topics");
    if (isOfferingCategory(context.category?.id, settings, site)) value.push("svdex-listing-topics");
    return value;
  });
  api.registerBehaviorTransformer("topic-list-item-click", ({ next, context }) => {
    const { event, topic, listContext, navigateToTopic } = context;
    if (listContext !== "discovery" || !event.currentTarget.closest(".svdex-events-topics") ||
        wantsNewWindow(event) || window.getSelection()?.type === "Range" ||
        event.target.closest("a, button, input, select, textarea, label, [role='button']")) {
      return next();
    }

    event.preventDefault();
    navigateToTopic(topic, topic.lastUnreadUrl);
  });
  api.registerValueTransformer("topic-list-item-class", ({ value, context }) => {
    if (context.topic.svdex_listing) value.push("svdex-listing-topic");
    return value;
  });
}
