import Service from "@ember/service";
import { tracked } from "@glimmer/tracking";

export default class ChatWorkspace extends Service {
  @tracked showPeople = false;

  selectPeople(show) {
    this.showPeople = show;
    const url = new URL(window.location.href);
    if (!/^\/chat\/(direct-messages|channels)\/?$/.test(url.pathname)) return;
    if (show) url.hash = "people";
    else if (url.hash === "#people") url.hash = "";
    if (url.href !== window.location.href) window.history.replaceState(window.history.state, "", url);
  }
}
