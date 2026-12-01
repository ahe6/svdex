import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { PEOPLE_FILTER_KEYS } from "../lib/svdex-people-filters";
import UsersController from "discourse/controllers/users";

export default class PeopleController extends UsersController {
  period = "all";
  @tracked svdex_organization = null;
  @tracked svdex_role = null;
  @tracked svdex_location = null;
  @tracked svdex_age_range = null;
  @tracked svdex_money_range = null;
  queryParams = ["period", "order", "asc", "name", "group", "exclude_usernames", "exclude_groups", ...PEOPLE_FILTER_KEYS];
  get hasPeopleFilters() { return PEOPLE_FILTER_KEYS.some(key => Boolean(this[key])); }
  get roles() { return this.model?.get?.("resultSetMeta.roles") || []; }
  get locations() { return (this.model?.get?.("resultSetMeta.locations") || []).map(name => ({ id: name, name })); }
  @action changeFilter(key, value) {
    if (PEOPLE_FILTER_KEYS.includes(key)) this.set(key, value || null);
  }
  @action clearFilters() { this.setProperties(Object.fromEntries(PEOPLE_FILTER_KEYS.map(key => [key, null]))); }

  loadGroups() {}
  loadUsers(params) {
    return super.loadUsers({ ...(params || this.params), svdex_people_directory: true, period: "all", group: this.siteSettings.svdex_people_group_name });
  }
}
