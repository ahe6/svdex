import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";

export default class OwnedListingsController extends Controller {
  queryParams = ["svdex_type", "section"];
  @tracked svdex_type = null;
  @tracked section = null;
}
