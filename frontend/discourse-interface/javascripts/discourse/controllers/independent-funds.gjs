import IndependentCompaniesController from "./independent-companies.gjs";
import { tracked } from "@glimmer/tracking";

export default class IndependentFundsController extends IndependentCompaniesController {
  @tracked kind = "funds";
  get isFund() { return true; }
}
