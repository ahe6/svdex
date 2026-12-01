import Service from "@ember/service";
import { tracked } from "@glimmer/tracking";

export default class SidebarActions extends Service {
  @tracked search;
  @tracked create;
  @tracked sort;
}
