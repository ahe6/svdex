import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import DirectorySearchModal from "./svdex-company-search-modal.gjs";

export default class DirectorySearchTrigger extends Component {
  @service modal;

  get title() { return this.args.controller.searchTitle || "Search people"; }
  get label() { return this.args.controller.searchLabel || "Search by name"; }

  @action open() {
    this.modal.show(DirectorySearchModal, { model: { controller: this.args.controller, title: this.title, label: this.label } });
  }

  <template>
    <DButton @icon="magnifying-glass" @translatedTitle={{this.title}} @translatedAriaLabel={{this.title}}
      @action={{this.open}} class="btn-default svdex-search-trigger {{if @controller.name 'has-active-search'}}" />
  </template>
}
