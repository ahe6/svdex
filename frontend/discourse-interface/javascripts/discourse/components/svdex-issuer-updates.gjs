import Component from "@glimmer/component";
import { action } from "@ember/object";
import { popupAjaxError } from "discourse/lib/ajax-error";
import TopicList from "discourse/components/topic-list/list";
import DLoadMore from "discourse/ui-kit/d-load-more";
import { ISSUER_UPDATES_LIST } from "../lib/svdex-feed-views";

export default class IssuerUpdates extends Component {
  @action async loadMore() {
    try {
      await this.args.list.loadMore();
    } catch (error) {
      this.args.list.set("loadingMore", false);
      popupAjaxError(error);
    }
  }

  <template>
    <section class="svdex-section" aria-label="Updates">
      {{#if @list.topics.length}}
        <DLoadMore @enabled={{@list.more_topics_url}} @isLoading={{@list.loadingMore}} @action={{this.loadMore}}>
          <TopicList @topics={{@list.topics}} @hideCategory={{true}} @listContext={{ISSUER_UPDATES_LIST}} class="svdex-issuer-updates-list" />
        </DLoadMore>
      {{else}}
        <p class="svdex-section-empty">No updates yet.</p>
      {{/if}}
    </section>
  </template>
}
