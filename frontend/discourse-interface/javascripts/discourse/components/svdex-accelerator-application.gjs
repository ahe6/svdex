import Component from "@glimmer/component";
import { action } from "@ember/object";
import { LinkTo } from "@ember/routing";
import { on } from "@ember/modifier";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import { ajax } from "discourse/lib/ajax";
import { extractError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";

export default class AcceleratorApplication extends Component {
  @service currentUser;
  @tracked submitting = false;
  @tracked applicationUrl;
  @tracked error;

  @action async apply(event) {
    event.preventDefault();
    if (this.submitting || this.applicationUrl) return;

    const application = Object.fromEntries(new FormData(event.currentTarget));
    this.submitting = true;
    this.error = null;
    try {
      const { url } = await ajax("/programs/accelerator/applications.json", { type: "POST", data: { accelerator_application: application } });
      this.applicationUrl = url;
    } catch (error) {
      this.error = extractError(error) || "Your application couldn’t be submitted. Please try again.";
    } finally {
      this.submitting = false;
    }
  }

  <template>
    {{#if this.applicationUrl}}
      <div role="status">
        <p>Application submitted.</p>
        <a href={{this.applicationUrl}}>View your application</a>
      </div>
    {{else if this.currentUser}}
      <form class="svdex-accelerator-form" {{on "submit" this.apply}}>
        <fieldset disabled={{this.submitting}}>
          <label for="accelerator-company">Company</label>
          <input id="accelerator-company" name="company" maxlength="100" required />
          <label for="accelerator-website">Website (optional)</label>
          <input id="accelerator-website" name="website" type="url" maxlength="400" />
          <label for="accelerator-description">What are you building?</label>
          <textarea id="accelerator-description" name="description" rows="4" maxlength="2000" required></textarea>
          <label for="accelerator-goals">What would you like help with?</label>
          <textarea id="accelerator-goals" name="goals" rows="4" maxlength="2000" required></textarea>
          {{#if this.error}}<p role="alert">{{this.error}}</p>{{/if}}
          <DButton @type="submit" class="btn-primary" @translatedLabel="Submit application" @isLoading={{this.submitting}} />
        </fieldset>
      </form>
    {{else}}
      <LinkTo @route="login" class="btn btn-primary">Log in to apply</LinkTo>
    {{/if}}
  </template>
}
