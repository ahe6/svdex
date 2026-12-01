import Component from "@glimmer/component";
import { concat, fn, hash } from "@ember/helper";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { cancel } from "@ember/runloop";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import discourseDebounce from "discourse/lib/debounce";
import { INPUT_DELAY } from "discourse/lib/environment";
import ChatUserAvatar from "discourse/plugins/chat/discourse/components/chat-user-avatar";
import ChatUserDisplayName from "discourse/plugins/chat/discourse/components/chat-user-display-name";
import DButton from "discourse/ui-kit/d-button";
import DConditionalLoadingSpinner from "discourse/ui-kit/d-conditional-loading-spinner";
import DFilterInput from "discourse/ui-kit/d-filter-input";

export default class ChatPeople extends Component {
  @service chat;
  @service chatApi;
  @service currentUser;
  @service router;
  @service siteSettings;

  @tracked query = "";
  @tracked people = [];
  @tracked loading = true;
  @tracked failed = false;
  @tracked opening;
  request = 0;
  searchTimer;

  @action updateQuery(event) {
    this.query = event.target.value;
    this.queueSearch();
  }

  @action clearSearch() {
    this.query = "";
    this.queueSearch();
  }

  queueSearch() {
    this.request++;
    this.loading = true;
    this.searchTimer = discourseDebounce(this, this.load, INPUT_DELAY);
  }

  @action async load() {
    const request = ++this.request;
    this.loading = true;
    this.failed = false;
    try {
      const { users } = await this.chatApi.chatables({
        term: this.query.trim(),
        include_users: true,
        include_groups: false,
        include_category_channels: false,
        include_direct_message_channels: false,
      });
      if (!this.isDestroying && request === this.request) {
        this.people = users.map(({ model }) => model)
          .filter(user => user.has_chat_enabled && user.id !== this.currentUser.id);
      }
    } catch {
      if (!this.isDestroying && request === this.request) this.failed = true;
    } finally {
      if (!this.isDestroying && request === this.request) this.loading = false;
    }
  }

  @action async message(username) {
    if (this.opening) return;
    this.opening = username;
    try {
      const channel = await this.chat.upsertDmChannel({ usernames: [username] });
      if (channel && !this.isDestroying) this.router.transitionTo("chat.channel", ...channel.routeModels);
    } finally {
      if (!this.isDestroying) this.opening = null;
    }
  }

  willDestroy() {
    cancel(this.searchTimer);
    super.willDestroy(...arguments);
  }

  <template>
    <div class="svdex-chat-people" {{didInsert this.load}}>
      <div class="svdex-chat-people__toolbar">
        <DFilterInput @value={{this.query}} @filterAction={{this.updateQuery}} @onClearInput={{this.clearSearch}}
          @icons={{hash left="magnifying-glass"}} placeholder="Search people" aria-label="Search people" maxlength="100" />
        {{#if this.siteSettings.enable_user_directory}}
          <LinkTo @route="users">All users</LinkTo>
        {{/if}}
      </div>
      <DConditionalLoadingSpinner @condition={{this.loading}}>
        {{#if this.failed}}
          <p role="status">Couldn’t load people.</p>
          <DButton class="btn-flat" @translatedLabel="Try again" @action={{this.load}} />
        {{else}}
          <ul class="svdex-chat-people__list">
            {{#each this.people key="id" as |person|}}
              <li>
                <div class="svdex-chat-people__identity">
                  <ChatUserAvatar @user={{person}} @avatarSize="small" @interactive={{false}} @showPresence={{false}} />
                  <ChatUserDisplayName @user={{person}} />
                </div>
                <DButton class="btn-flat" @translatedLabel="Message" @translatedAriaLabel={{concat "Message " person.username}}
                  @disabled={{if this.opening true false}} @isLoading={{eq this.opening person.username}}
                  @action={{fn this.message person.username}} />
              </li>
            {{else}}
              <li role="status">No people found.</li>
            {{/each}}
          </ul>
        {{/if}}
      </DConditionalLoadingSpinner>
    </div>
  </template>
}
