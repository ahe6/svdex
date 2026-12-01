import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { NotificationLevels } from "discourse/lib/notification-levels";
import DButton from "discourse/ui-kit/d-button";

export default class FollowEntity extends Component {
  @service currentUser;
  @tracked level = null;
  @tracked saving = false;

  get tagId() { return this.args.tagUrl?.match(/\/(\d+)\/?$/)?.[1]; }
  get endpoint() { return `/tag/${this.tagId}/notifications.json`; }
  get following() { return [NotificationLevels.WATCHING, NotificationLevels.WATCHING_FIRST_POST].includes(this.level); }

  @action async load() {
    const endpoint = this.endpoint;
    this.level = null;
    try {
      const { tag_notification: tag } = await ajax(endpoint);
      if (!this.isDestroying && this.endpoint === endpoint) this.level = tag.notification_level;
    } catch {
      // Related topics remain available when notification settings cannot load.
    }
  }

  @action async toggle() {
    const level = this.following ? NotificationLevels.REGULAR : NotificationLevels.WATCHING_FIRST_POST;
    this.saving = true;
    try {
      await ajax(this.endpoint, { type: "PUT", data: { tag_notification: { notification_level: level } } });
      this.level = level;
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.saving = false;
    }
  }

  <template>
    {{#if (and this.currentUser this.tagId)}}
      <span class="svdex-follow-entity" {{didInsert this.load}} {{didUpdate this.load @tagUrl}}>
        <DButton @translatedLabel={{if this.following "Following" "Follow"}}
          @translatedAriaLabel="Follow updates" aria-pressed={{if this.following "true" "false"}}
          class={{if (eq this.level null) "svdex-follow-pending"}}
          @disabled={{or this.saving (eq this.level null)}} @action={{this.toggle}} />
      </span>
    {{/if}}
  </template>
}
