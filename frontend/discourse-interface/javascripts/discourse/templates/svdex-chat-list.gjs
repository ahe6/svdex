import Component from "@glimmer/component";
import { on } from "@ember/modifier";
import { LinkTo } from "@ember/routing";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import ChatChannelListFilterToggle from "discourse/plugins/chat/discourse/components/chat-channel-list-filter-toggle";
import ChatChannelListOptionsButton from "discourse/plugins/chat/discourse/components/chat-channel-list-options-button";
import OpenDrawerButton from "discourse/plugins/chat/discourse/components/chat/navbar/open-drawer-button";
import ChannelsListDirect from "discourse/plugins/chat/discourse/components/channels-list-direct";
import ChannelsListPublic from "discourse/plugins/chat/discourse/components/channels-list-public";
import ChatPeople from "../components/svdex-chat-people.gjs";

class InboxDirectMessages extends ChannelsListDirect {
  get channelList() {
    const pinned = [];
    const regular = [];
    for (const channel of this.chatChannelsManager.directMessageChannelsByPreference) {
      (channel.currentUserMembership?.starred ? pinned : regular).push(channel);
    }
    pinned.sort((first, second) =>
      (Date.parse(second.lastMessage?.createdAt) || 0) - (Date.parse(first.lastMessage?.createdAt) || 0)
    );
    return [...pinned, ...regular];
  }
}

export default class ChatList extends Component {
  @service chat;
  @service currentUser;
  @service router;
  @service siteSettings;
  @service("svdex-chat-workspace") workspace;

  get canSeeMessages() { return Boolean(this.currentUser && this.chat.userCanAccessDirectMessages); }
  get canFindPeople() { return this.canSeeMessages && this.chat.userCanDirectMessage; }
  get canSeeChannels() { return this.siteSettings.enable_public_channels; }
  get showPeople() { return this.workspace.showPeople && this.canFindPeople; }
  get showChannels() { return this.router.currentRouteName === "chat.channels" && this.canSeeChannels; }
  get showMessages() { return this.router.currentRouteName === "chat.direct-messages" && this.canSeeMessages; }
  get listSection() { return this.showChannels ? "channels" : "dms"; }
  get section() { return this.showPeople ? "people" : this.listSection; }
  get title() { return this.showPeople ? "Find people" : this.showChannels ? "Channels" : "Messages"; }

  @action openPeople() { this.workspace.selectPeople(true); }

  @action selectRoute(event) {
    if (event.button === 0 && !event.metaKey && !event.ctrlKey && !event.shiftKey && !event.altKey) {
      this.workspace.selectPeople(false);
    }
  }

  <template>
    <div class="c-routes svdex-chat-list">
      {{#if (or this.showChannels this.showMessages)}}
        <section class="svdex-chat-panel" aria-labelledby="svdex-chat-heading">
          <header class="svdex-chat-panel__header">
            <h2 id="svdex-chat-heading" class="sr-only">{{this.title}}</h2>
            <nav class="svdex-chat-panel__nav svdex-mobile-workspace-tabs" aria-label="Chat views">
              <ul class="nav nav-pills">
                {{#if this.canSeeMessages}}
                  <li><LinkTo @route="chat.direct-messages" @activeClass="svdex-chat-route-active"
                    aria-current={{if (eq this.section "dms") "page"}} {{on "click" this.selectRoute}}>Messages</LinkTo></li>
                {{/if}}
                {{#if this.canSeeChannels}}
                  <li><LinkTo @route="chat.channels" @activeClass="svdex-chat-route-active"
                    aria-current={{if (eq this.section "channels") "page"}} {{on "click" this.selectRoute}}>Channels</LinkTo></li>
                {{/if}}
                {{#if this.canFindPeople}}
                  <li><DButton class="btn-flat svdex-chat-find-people" @translatedLabel="Find people"
                    @ariaPressed={{this.showPeople}} @action={{this.openPeople}} /></li>
                {{/if}}
              </ul>
            </nav>
            <div class="svdex-chat-panel__actions">
              {{#if this.currentUser}}
                <ChatChannelListFilterToggle @section={{this.listSection}} />
                <ChatChannelListOptionsButton @section={{this.listSection}} />
              {{/if}}
              <OpenDrawerButton />
            </div>
          </header>
          <div class="svdex-chat-panel__body" tabindex="0" role="group" aria-label={{this.title}}>
            {{#if this.showPeople}}
              <ChatPeople />
            {{else if this.showChannels}}
              <ChannelsListPublic />
            {{else}}
              <InboxDirectMessages />
            {{/if}}
          </div>
        </section>
      {{/if}}
    </div>
  </template>
}
