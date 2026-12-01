import Component from "@glimmer/component";
import { action } from "@ember/object";
import { getOwner } from "@ember/owner";
import { next } from "@ember/runloop";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import { interestCategory, interestSide, interestViewUrl, openInterestTopic } from "../lib/svdex-interest-topics";

export default class InterestTopicButton extends Component {
  @service composer;
  @service currentUser;
  @service router;
  @service site;

  get category() { return interestCategory(this.site); }

  @action async open() {
    if (!this.currentUser) return getOwner(this).lookup("route:application").send("showLogin");
    const category = this.category;
    if (!category?.canCreateTopic) return;
    const { side, subject, enterDeals } = this.args;
    const { composer, router } = this;
    if (enterDeals) {
      try {
        await router.transitionTo(interestViewUrl(category, side)).followRedirects();
      } catch (error) {
        if (error.name === "TransitionAborted") return;
        throw error;
      }
      next(() => {
        if (interestSide(router.currentRoute?.queryParams) === side) {
          return openInterestTopic(composer, category, side, subject);
        }
      });
      return;
    }
    return openInterestTopic(composer, category, side, subject);
  }

  <template>
    {{#if this.category}}
      <DButton ...attributes @icon={{@icon}} @translatedLabel={{@label}} @translatedTitle={{@title}}
        @translatedAriaLabel={{@title}} @action={{this.open}} @disabled={{if this.currentUser (unless this.category.canCreateTopic true)}} />
    {{/if}}
  </template>
}
