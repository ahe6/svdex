import Component from "@glimmer/component";
import { service } from "@ember/service";
import InterestTopicButton from "./svdex-interest-topic-button.gjs";
import { interestCategory } from "../lib/svdex-interest-topics";

export default class PostBid extends Component {
  static shouldRender({ post }) {
    return post.post_number === 1 && !post.deleted_at && !post.hidden && Boolean(post.topic?.svdex_listing);
  }
  @service siteSettings;
  @service site;
  get publicInterest() {
    const categoryId = Number(this.args.post.topic.category_id);
    return categoryId > 0 && categoryId === Number(this.siteSettings.svdex_public_offerings_category_id) &&
      this.site.categories.some(category => Number(category.id) === categoryId && !category.read_restricted) &&
      Boolean(interestCategory(this.site));
  }
  get openOffering() { return !this.args.post.topic.closed && !this.args.post.topic.archived; }
  <template>
    {{#if this.publicInterest}}
      {{#if this.openOffering}}
        <InterestTopicButton ...attributes @subject={{@post.topic.title}}
          @side="buy" @label="Buy interest" @title="Post public buy interest" class="post-action-menu__svdex-bid btn-primary" />
      {{/if}}
    {{/if}}
  </template>
}
