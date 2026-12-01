import Component from "@glimmer/component";
import { service } from "@ember/service";
import DirectMessageButton from "./svdex-direct-message-button.gjs";

export default class ListingContact extends Component {
  static shouldRender({ post }) {
    const topic = post.topic;
    return post.firstPost && Boolean(topic?.svdex_contact_chat_username);
  }

  @service chat;
  get listingPath() { return this.args.listingPath ?? `/t/-/${this.args.post?.topic?.id}`; }
  get username() { return this.args.username ?? this.args.post?.topic?.svdex_contact_chat_username; }
  get canMessage() { return this.username && this.chat.userCanDirectMessage; }

  get draft() {
    const listing = new URL(this.listingPath, window.location.origin).href;
    return `Regarding [this listing](${listing}):\n\n`;
  }

  <template>
    {{#if this.canMessage}}
      <div class="svdex-listing-contact">
        <DirectMessageButton class="btn-flat svdex-listing-message" @username={{this.username}}
          @draft={{this.draft}} @title="Message author" />
      </div>
    {{/if}}
  </template>
}
