import CompaniesRoute from "./companies";

export default class FundsRoute extends CompaniesRoute {
  defaultKind = "funds";

  model(params) {
    return super.model({ ...params, kind: this.defaultKind, order: params.order || "svdex_aum" });
  }

  titleToken() { return "Funds"; }
}
