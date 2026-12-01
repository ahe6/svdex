import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";

export default class IndependentCompanyController extends Controller {
  queryParams = ["view"];
  @tracked view = "company";
}
