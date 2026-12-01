import Controller from "@ember/controller";

export default class SecuritiesAllController extends Controller {
  queryParams = ["q", "sort", "page"];
  q = "";
  sort = "";
  page = 1;
}
