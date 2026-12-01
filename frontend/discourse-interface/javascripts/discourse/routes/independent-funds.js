import IndependentCompaniesRoute from "./independent-companies";

export default class IndependentFundsRoute extends IndependentCompaniesRoute {
  defaultKind = "funds";

  model(params) {
    return super.model({ ...params, kind: this.defaultKind, order: params.order || "svdex_aum" });
  }

  titleToken() { return "Funds"; }
}
