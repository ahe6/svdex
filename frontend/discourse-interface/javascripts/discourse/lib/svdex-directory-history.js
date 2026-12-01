import { getOwner } from "@ember/owner";
import { schedule } from "@ember/runloop";

const DIRECTORY_ENTRY = Symbol("svdex-directory-entry");
const directories = new Set(["companies", "funds", "people", "independent-companies", "independent-people", "independent-funds"]);
const tableScroller = () => document.querySelector(".users-directory .horizontal-scroll-sync__content");

export function directorySnapshot(controller, routeName) {
  if (controller.isLoading || !controller.model?.content?.length) return;

  return {
    routeName,
    userId: controller.currentUser?.id,
    model: controller.model,
    fields: {
      params: controller.params,
      nameInput: controller.nameInput,
      order: controller.order,
      period: controller.period,
      ...(controller.kind !== undefined && { kind: controller.kind }),
    },
    left: tableScroller()?.scrollLeft || 0,
    top: window.scrollY,
  };
}

export function rememberDirectory(api, router, historyStore) {
  router.on("routeWillChange", ({ from, to }) => {
    if (!directories.has(from?.name) || from.name === to?.name) return;
    const controller = api.container.lookup(`controller:${from.name}`);
    const saved = directorySnapshot(controller, from.name);
    if (saved) historyStore.set(DIRECTORY_ENTRY, saved);
  });
}

export function restoreDirectory(route, controller, columns) {
  const owner = getOwner(route);
  const historyStore = owner.lookup("service:history-store");
  const requested = owner.lookup("service:svdex-browse-return").returning?.directory;
  const saved = requested || (historyStore.isPoppedState && historyStore.get(DIRECTORY_ENTRY));
  if (!saved || saved.routeName !== route.routeName || saved.userId !== route.currentUser?.id) return false;

  controller.setProperties({ ...saved.fields, model: saved.model, columns, isLoading: false });
  schedule("afterRender", () => requestAnimationFrame(() => {
    if (route.router.currentRouteName !== route.routeName) return;
    window.scrollTo(0, saved.top);
    const scroller = tableScroller();
    if (scroller) scroller.scrollLeft = saved.left;
  }));
  return true;
}
