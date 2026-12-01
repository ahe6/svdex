export default {
  resource: "discovery",
  path: "/",
  map() {
    this.route("overview", { path: "/all-forums" });
  },
};
