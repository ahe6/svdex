import { openAddSecurity } from "../components/svdex-add-security.gjs";
import registerDiscoveryTabs from "./svdex-discovery-tabs.gjs";
import { isOverviewDirectory } from "../lib/svdex-sector-navigation";
import DiscoveryTopicHeader, { DealTermsHeading } from "../components/svdex-discovery-topic-header.gjs";
import SectorFilter from "../components/svdex-sector-filter.gjs";
import FeedSearch from "../components/svdex-feed-search.gjs";
import EventViewToggle from "../components/svdex-event-view-toggle.gjs";
import EventsNavigation from "../components/svdex-events-navigation.gjs";
import { isOfferingCategory } from "../lib/svdex-offering-categories";
import { interestSide, isInterestCategory, openInterestTopic } from "../lib/svdex-interest-topics";
import { action } from "@ember/object";
import { themePrefix } from "virtual:theme";
import { scheduleOnce } from "@ember/runloop";
import DiscourseURL, { getCategoryAndTagUrl } from "discourse/lib/url";
import { ALL_TAGS_ID, NO_TAG_ID, NONE_TAG } from "discourse/select-kit/components/tag-drop";
import CategoryHeading from "../components/svdex-category-heading.gjs";
import ListingMobileFilters from "../components/svdex-mobile-filters.gjs";
import ListingQuickFilters from "../components/svdex-listing-quick-filters.gjs";
import CompanyTabs from "../components/svdex-securities-tabs.gjs";
import CatalogSidebar from "../components/svdex-catalog-sidebar.gjs";
import DealViews from "../components/svdex-deal-views.gjs";
import DealFilterSummary from "../components/svdex-deal-filter-summary.gjs";
import DirectorySidebar from "../components/svdex-directory-sidebar.gjs";
import SidebarCreateTopic from "../components/svdex-sidebar-create-topic.gjs";
import NavItem, { customNavItemHref } from "discourse/models/nav-item";
import { feedViews, feedViewHref, isEventsCategory, isUpdatesFeed } from "../lib/svdex-feed-views";

export default function registerDiscoveryNavigation(api, { settings, router, site }) {
  registerDiscoveryTabs(api);
  api.renderInOutlet("after-create-topic-button", SidebarCreateTopic);
  api.modifyClass("route:discovery.latest", {
    pluginId: "svdex-feed-title",
    titleToken() { return "Updates"; },
  });
  api.renderInOutlet("before-sidebar-sections", CatalogSidebar);
  api.renderInOutlet("before-sidebar-sections", DirectorySidebar);
  api.renderInOutlet("before-list-area", DealViews);
  api.renderInOutlet("before-list-area", DealFilterSummary);
  api.renderInOutlet("after-create-topic-button", EventViewToggle);
  api.renderInOutlet("topic-list-heading-bottom", DealTermsHeading);
  const onUpdates = () => isUpdatesFeed({ routeName: router.currentRouteName, query: router.currentRoute?.queryParams });
  const onSecondary = () => {
    const query = router.currentRoute?.queryParams;
    return query?.svdex_view !== "directory" && query?.svdex_deal_type === "secondary";
  };
  api.registerValueTransformer("navigation-items", ({ value: items, context }) => {
    const query = router.currentRoute?.queryParams || {};
    const currentUser = api.getCurrentUser();
    if (onUpdates()) {
      const params = new URLSearchParams();
      if (query.tags?.length) params.set("tags", Array.isArray(query.tags) ? query.tags.join(" ") : query.tags);
      if (query.search) params.set("search", query.search);
      const views = [["1", "Latest"], ...(currentUser ? [["following", "Following"]] : [])];
      return views.map(([view, label]) => {
        params.set("svdex_topics", view);
        return NavItem.create({ name: `svdex-${label.toLowerCase()}`, displayName: label, title: label,
          filterType: "latest", active: (query.svdex_topics === "following" ? "following" : "1") === view,
          svdexHref: `/latest?${params}` });
      });
    }
    const { category, tag } = context;
    if (isEventsCategory(category, settings) && settings.discourse_post_event_enabled &&
        !router.currentRouteName?.startsWith("discourse-post-event-upcoming-events")) {
      const views = [["upcoming", "Upcoming"], ["past", "Past"], ...(currentUser ? [["mine", "My Events"]] : [])];
      const base = NavItem.pathFor("latest", { category, tag });
      return views.map(([view, label]) => NavItem.create({ name: `svdex-event-${view}`, displayName: label, title: label,
        filterType: "latest", active: (query.svdex_view || "upcoming") === view,
        svdexHref: feedViewHref(base, query, view) }));
    }
    const config = feedViews({ ...context, settings, site, routeName: router.currentRouteName, query });
    if (!config) return items;
    if (!config.views.length) return [];
    const noSubcategories = items.some(item => item.noSubcategories);
    const tabs = config.views.map(([view, label]) => {
      const filterType = view === "top" ? "top" : "latest";
      const path = feedViewHref(NavItem.pathFor(filterType, { category, noSubcategories, tag }), query, view);
      return NavItem.create({ name: `svdex-${view}`, displayName: label, title: label,
        filterType, active: view === config.selected, svdexHref: path });
    });
    return [...tabs, ...items.filter(item => !["latest", "top"].includes(item.name))];
  });
  api.registerValueTransformer("topic-list-columns", ({ value: columns, context }) => {
    if (context.listContext !== "discovery") return columns;
    const { category } = context;
    const securitiesInterest = isInterestCategory(category) && interestSide(router.currentRoute?.queryParams);
    if (isEventsCategory(category, settings) || securitiesInterest || isOfferingCategory(category?.id, settings, site)) {
      columns.replace("topic", { header: DiscoveryTopicHeader });
    }
    return columns;
  });
  api.renderInOutlet("top-notices", EventsNavigation);
  api.registerValueTransformer("create-topic-icon", () => "plus");
  api.registerValueTransformer("create-topic-label", ({ value, context }) => {
    if (isOfferingCategory(context.category?.id, settings, site)) {
      return themePrefix(onSecondary() ? "deals.add_secondary" : "deals.add_security");
    }
    if (value !== "topic.create" && value !== "") return value;
    if (isInterestCategory(context.category)) {
      const side = interestSide(router.currentRoute?.queryParams);
      if (side) return themePrefix(side === "sell" ? "deals.new_ask" : "deals.new_bid");
    }
    return value;
  });
  api.registerValueTransformer("can-create-topic-button", ({ value, context }) => {
    const routeName = router.currentRouteName;
    if (isOverviewDirectory(routeName) || routeName?.startsWith("chat")) return false;
    if (isOfferingCategory(context.category?.id, settings, site)) return true;
    if (onUpdates()) return false;
    if (api.getCurrentUser()) return value;
    const category = context.category;
    const publicSubmission = isOfferingCategory(category?.id, settings, site) ||
      ["discussion", "interest"].includes(category?.slug) ||
      Number(category?.id) > 0 && Number(category.id) === Number(settings.svdex_events_category_id);
    return publicSubmission || value;
  });
  api.registerBehaviorTransformer("create-topic-button-click", ({ next, context }) => {
    const currentUser = api.getCurrentUser();
    if (!currentUser) return DiscourseURL.routeTo("/login");
    if (onUpdates()) return;
    if (isOfferingCategory(context.category?.id, settings, site)) {
      return openAddSecurity({ currentUser, modal: api.container.lookup("service:modal"), settings, site }, {
        category: context.category,
        tag: context.tag,
        secondary: onSecondary(),
      });
    }
    const side = isInterestCategory(context.category) && interestSide(router.currentRoute?.queryParams);
    if (side && context.category.canCreateTopic) {
      return openInterestTopic(api.container.lookup("service:composer"), context.category, side);
    }
    return next();
  });
  // Suppress only this toolbar's split menu; native create/resume and the
  // current user's actual draft count stay intact elsewhere.
  const singleCreateAction = Base => class extends Base {
    didReceiveAttrs() {
      super.didReceiveAttrs(...arguments);
      this.set("draftCount", 0);
    }
  };
  singleCreateAction.pluginId = "svdex-single-create-action";
  api.modifyClass("component:d-navigation", singleCreateAction);

  // The pinned core search toggle translates its ariaLabel twice. Its
  // visible text already provides the correct accessible name.
  api.onPageChange(() => scheduleOnce("afterRender", null, () => {
    const toggle = document.querySelector(".advanced-filters__toggle");
    if (toggle?.getAttribute("aria-label") === "[en.Advanced filters]") toggle.removeAttribute("aria-label");
  }));

  // One native category selector contains the already-authorized category
  // list, including children. Keep core's hierarchy while editing categories.
  const unifiedCategoryBreadcrumbs = Base => class extends Base {
    get hidden() {
      return super.hidden || (!this.editingCategory && (onUpdates() || isInterestCategory(this.args.category)));
    }

    get categoryBreadcrumbs() {
      if (this.editingCategory) return super.categoryBreadcrumbs;
      return [{
        category: this.args.category,
        parentCategory: undefined,
        options: this.args.categories,
        isSubcategory: false,
        noSubcategories: this.args.noSubcategories,
        hasOptions: true,
      }];
    }
  };
  unifiedCategoryBreadcrumbs.pluginId = "svdex-unified-category-selector";
  api.modifyClass("component:bread-crumbs", unifiedCategoryBreadcrumbs);

  // Preserve deal filters when selecting a tag.
  const extendTagDrop = Base => class extends Base {
    @action
    onChange(value, tag) {
      const category = this.currentCategory;
      const side = isInterestCategory(category) && interestSide(router.currentRoute?.queryParams);
      if (!side && !isOfferingCategory(category?.id, settings, site)) return super.onChange(value, tag);
      const selected = value === NO_TAG_ID ? NONE_TAG : value === ALL_TAG_ID ? null : (tag?.targetTag || tag);
      const current = new URL(router.currentURL, window.location.origin);
      const params = current.searchParams;
      params.delete("page");
      const path = getCategoryAndTagUrl(category, !this.noSubcategories, selected);
      if (side) return DiscourseURL.routeToUrl(`${path}${params.size ? `?${params}` : ""}`);
      params.delete("no_tags");
      const remainingTags = (params.get("tags") || "").split(/\s+/).filter(name => name && name !== this.tag?.name);
      if (value !== NO_TAG_ID && remainingTags.length) {
        const names = [...new Set([selected?.name, ...remainingTags].filter(Boolean))];
        params.set("tags", names.join(" "));
        params.set("match_all_tags", "true");
      } else {
        params.delete("tags");
        params.delete("match_all_tags");
      }
      const sort = current.pathname.match(/\/l\/(latest|top|new|unread|unseen|hot|posted)$/)?.[0] || "";
      DiscourseURL.routeToUrl(`${path}${sort}${params.size ? `?${params}` : ""}`);
    }
  };
  extendTagDrop.pluginId = "svdex-catalog-tag-filters";
  api.modifyClass("component:tag-drop", extendTagDrop);

  customNavItemHref(item => {
    if (item.svdexHref) return item.svdexHref;
    const tags = item.currentRouteQueryParams?.tags;
    const company = item.currentRouteQueryParams?.svdex_company;
    const valuation = item.currentRouteQueryParams?.svdex_valuation;
    const security = item.currentRouteQueryParams?.svdex_security;
    const exemption = item.currentRouteQueryParams?.svdex_exemption;
    const active = item.currentRouteQueryParams?.svdex_active;
    if ((!tags && !company && !valuation && !security && !exemption && !active) || !isOfferingCategory(item.category?.id, settings, site)) return;
    const path = NavItem.pathFor(item.filterType, { category: item.category, noSubcategories: item.noSubcategories, tag: item.tag });
    const params = new URLSearchParams();
    if (tags) params.set("tags", Array.isArray(tags) ? tags.join(" ") : tags);
    if (company) params.set("svdex_company", company);
    if (valuation) params.set("svdex_valuation", valuation);
    if (security) params.set("svdex_security", security);
    if (exemption) params.set("svdex_exemption", exemption);
    if (active) params.set("svdex_active", active);
    if (item.currentRouteQueryParams.match_all_tags !== undefined) {
      params.set("match_all_tags", String(item.currentRouteQueryParams.match_all_tags));
    }
    return `${path}?${params}`;
  });
  const onOfferings = category => isOfferingCategory(category?.id, settings, site);
  api.renderInOutlet("before-create-topic-button", <template>
    {{#if (onOfferings @outletArgs.category)}}<CompanyTabs @offerings={{true}} @mobileOnly={{true}} />{{/if}}
  </template>);
  api.renderInOutlet("before-create-topic-button", FeedSearch);
  api.renderInOutlet("before-create-topic-button", <template>
    {{#if (onOfferings @outletArgs.category)}}
      <ListingQuickFilters @offering={{true}} @outletArgs={{@outletArgs}} />
    {{/if}}
  </template>);
  api.renderInOutlet("before-create-topic-button", SectorFilter);
  api.renderInOutlet("before-create-topic-button", ListingMobileFilters);
  api.renderInOutlet("after-breadcrumbs", CategoryHeading);
}
