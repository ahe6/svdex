import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import DButton from "discourse/ui-kit/d-button";

export default class DirectMessageButton extends Component {
  @service chatStateManager;
  @service router;
  @tracked opening = false;

  @action async open() {
    if (this.opening) return;

    this.opening = true;
    try {
      this.chatStateManager.prefersFullPage();
      await this.router.transitionTo("chat.new-message", {
        queryParams: { recipients: this.args.username, message: this.args.draft ?? null },
      });
    } catch (error) {
      if (error.name !== "TransitionAborted") throw error;
    } finally {
      if (!this.isDestroying) this.opening = false;
    }
  }

  <template>
    <DButton ...attributes @icon={{@icon}} @translatedLabel="Message" @translatedTitle={{@title}}
      @translatedAriaLabel="Message" @isLoading={{this.opening}} @action={{this.open}} />
  </template>
}
