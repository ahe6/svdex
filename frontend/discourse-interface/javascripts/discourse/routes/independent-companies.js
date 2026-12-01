import CompaniesRoute from "./companies";
import { screenerOrder } from "../lib/svdex-company-filters";
export default class IndependentCompaniesRoute extends CompaniesRoute {
  beforeModel() {} // Published company facts do not depend on account visibility.
  model(params) { return { params: { ...params, kind: params.kind || "all", order: screenerOrder(params.order) }, columns: [] }; }
  titleToken() { return "Companies"; }
}
