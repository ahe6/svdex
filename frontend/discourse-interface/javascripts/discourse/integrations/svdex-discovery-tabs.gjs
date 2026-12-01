export default function registerDiscoveryTabs(api) {
  // The native All categories sidebar link leads to the combined directory.
  api.modifyClass("route:discovery.categories", {
    pluginId: "svdex-overview-directory",
    beforeModel() {
      if (this.routeName === "discovery.categories") {
        return this.router.replaceWith("discovery.overview");
      }
      return this._super(...arguments);
    },
  });
}
