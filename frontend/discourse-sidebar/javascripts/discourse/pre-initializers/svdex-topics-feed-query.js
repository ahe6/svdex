import { addDiscoveryQueryParam } from "discourse/controllers/discovery/list";

export default {
  name: "svdex-topics-feed-query",
  before: "inject-discourse-objects",
  initialize() {
    addDiscoveryQueryParam("svdex_topics", { replace: false, refreshModel: true });
  },
};
