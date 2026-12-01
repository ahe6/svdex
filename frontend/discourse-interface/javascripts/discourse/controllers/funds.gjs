import CompaniesController from "./companies.gjs";
import { tracked } from "@glimmer/tracking";

export default class FundsController extends CompaniesController {
  @tracked kind = "funds";
  get isFund() { return true; }
}
