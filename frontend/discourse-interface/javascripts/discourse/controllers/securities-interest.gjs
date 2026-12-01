import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";

export default class SecuritiesInterestController extends Controller {
  queryParams = ["view"];
  @tracked view = "offerings";
}
