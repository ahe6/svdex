import { apiInitializer } from "discourse/lib/api";
import { isUpdatesFeed, ISSUER_UPDATES_LIST } from "../lib/svdex-feed-views";
import { UpdatesMobileActivity, UpdatesActivityCell, UpdatesActivityHeader } from "../components/svdex-updates-activity.gjs";
import LatestSidebar from "../components/svdex-updates-sidebar.gjs";
import DiscoveryTopicHeader from "../components/svdex-discovery-topic-header.gjs";

export default apiInitializer(api => {
  const router = api.container.lookup("service:router");
  const onUpdates = () => isUpdatesFeed({ routeName: router.currentRouteName, query: router.currentRoute?.queryParams });
  const onUpdatesList = ({ listContext }) => listContext === ISSUER_UPDATES_LIST || (listContext === "discovery" && onUpdates());

  const url = new URL(window.location.href);
  const initialRoute = url.pathname === "/top" ? "discovery.top" : url.pathname === "/latest" ? "discovery.latest" : null;
  if (isUpdatesFeed({ routeName: initialRoute, query: Object.fromEntries(url.searchParams) })) {
    document.body.classList.add("svdex-updates-page");
  }
  router.on("routeWillChange", ({ to }) => {
    if (isUpdatesFeed({ routeName: to?.name, query: to?.queryParams })) document.body.classList.add("svdex-updates-page");
  });
  router.on("routeDidChange", transition => {
    if (transition.isAborted) return;
    const { classList } = document.body;
    const fromLatest = isUpdatesFeed({ routeName: transition.from?.name, query: transition.from?.queryParams });
    const updatesContext = fromLatest || classList.contains("svdex-updates-page") || classList.contains("svdex-updates-topic");
    classList.toggle("svdex-updates-topic", Boolean(updatesContext && transition.to?.name?.startsWith("topic.")));
    classList.toggle("svdex-updates-page", onUpdates());
  });
  api.renderInOutlet("after-sidebar-sections", LatestSidebar);
  api.registerValueTransformer("topic-list-item-expand-pinned", ({ value, context }) => onUpdatesList(context) || value);
  api.registerValueTransformer("topic-list-class", ({ value, context }) => {
    if (onUpdatesList(context)) value.push("svdex-updates-list");
    return value;
  });
  api.registerValueTransformer("topic-list-columns", ({ value: columns, context }) => {
    if (!onUpdatesList(context)) return columns;

    columns.replace("topic", { header: DiscoveryTopicHeader });
    columns.delete("views");
    columns.delete("activity");
    columns.delete("replies");
    columns.add("svdex-updates-activity", {
      header: UpdatesActivityHeader,
      item: UpdatesActivityCell,
    });
    return columns;
  });
  api.renderInOutlet("topic-list-after-main-link", UpdatesMobileActivity);
});
