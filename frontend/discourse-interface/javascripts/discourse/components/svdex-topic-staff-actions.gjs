import { getOwner } from "@ember/owner";
import Component from "@glimmer/component";
import TopicAdminMenu from "discourse/components/topic-admin-menu";

export default class TopicStaffActions extends Component {
  static shouldRender({ post, state }) {
    return state.currentUser?.staff && post.firstPost && !post.topic?.isPrivateMessage;
  }

  topicController = getOwner(this).lookup("controller:topic");
  topicRoute = getOwner(this).lookup("route:topic");

  <template>
    <TopicAdminMenu @buttonClasses="btn-flat svdex-inline-topic-admin" @topic={{@post.topic}}
      @convertToPrivateMessage={{this.topicController.convertToPrivateMessage}}
      @convertToPublicTopic={{this.topicController.convertToPublicTopic}}
      @deleteTopic={{this.topicController.deleteTopic}} @recoverTopic={{this.topicController.recoverTopic}}
      @resetBumpDate={{this.topicController.resetBumpDate}} @showChangeTimestamp={{this.topicRoute.showChangeTimestamp}}
      @showFeatureTopic={{this.topicRoute.showFeatureTopic}} @showTopicSlowModeUpdate={{this.topicRoute.showTopicSlowModeUpdate}}
      @showTopicTimerModal={{this.topicRoute.showTopicTimerModal}} @toggleArchived={{this.topicController.toggleArchived}}
      @toggleClosed={{this.topicController.toggleClosed}} @toggleMultiSelect={{this.topicController.toggleMultiSelect}}
      @toggleVisibility={{this.topicController.toggleVisibility}} />
  </template>
}
