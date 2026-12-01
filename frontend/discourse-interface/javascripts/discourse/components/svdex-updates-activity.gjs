import Component from "@glimmer/component";
import { service } from "@ember/service";
import dFormatDate from "discourse/ui-kit/helpers/d-format-date";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import dNumber from "discourse/ui-kit/helpers/d-number";
import { i18n } from "discourse-i18n";
import { isIssuerUpdates, isUpdatesFeed } from "../lib/svdex-feed-views";

const UpdatesActivity = <template>
  <div class="svdex-updates-activity">
    <a class="svdex-updates-activity-time" href={{@topic.firstPostUrl}}>
      {{dFormatDate @topic.created_at format="tiny"}}
    </a>
    <a class="svdex-updates-activity-replies" href={{@topic.firstPostUrl}}
      aria-label={{i18n "topic.reply_count_link" count=@topic.replyCount}}>
      {{dIcon "comment"}}
      {{dNumber @topic.replyCount noTitle="true"}}
    </a>
  </div>
</template>;

export const UpdatesActivityHeader = <template>
  <th scope="col" class="topic-list-data svdex-updates-activity-header">Activity</th>
</template>;

export const UpdatesActivityCell = <template>
  <td class="topic-list-data svdex-updates-activity-cell"><UpdatesActivity @topic={{@topic}} /></td>
</template>;

export class UpdatesMobileActivity extends Component {
  @service router;

  get visible() {
    const location = { routeName: this.router.currentRouteName, query: this.router.currentRoute?.queryParams };
    return isUpdatesFeed(location) || isIssuerUpdates(location);
  }

  <template>
    {{#if this.visible}}
      <div class="svdex-updates-mobile-activity"><UpdatesActivity @topic={{@outletArgs.topic}} /></div>
    {{/if}}
  </template>
}
