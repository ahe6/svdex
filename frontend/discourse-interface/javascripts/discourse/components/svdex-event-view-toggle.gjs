import Component from "@glimmer/component";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import moment from "moment";
import { isEventsCategory } from "../lib/svdex-feed-views";

export default class EventViewToggle extends Component {
  @service router;
  @service currentUser;
  @service site;
  @service siteSettings;

  get category() { return this.args.category ?? this.args.outletArgs?.category; }

  get visible() {
    return this.siteSettings.discourse_post_event_enabled && isEventsCategory(this.category, this.siteSettings) &&
      this.site.desktopView === Boolean(this.args.sidebar);
  }

  get calendar() {
    return this.router.currentRouteName?.startsWith("discourse-post-event-upcoming-events");
  }

  get listHref() { return this.calendar ? this.category.url : this.router.currentURL; }
  get calendarHref() {
    if (this.calendar) return this.router.currentURL;
    const timezone = this.currentUser?.user_option?.timezone;
    const today = timezone ? moment.tz(timezone) : moment();
    return this.router.urlFor("discourse-post-event-upcoming-events.index", "week", today.year(), today.month() + 1, today.date());
  }

  <template>
    {{#if this.visible}}
      <div class="svdex-events-view-bar">
        <nav class="svdex-events-view-switch" aria-label="Event view">
          {{#if this.site.mobileView}}
            <DButton class="btn-default svdex-event-view-trigger"
              @href={{if this.calendar this.listHref this.calendarHref}}
              @icon={{if this.calendar "list" "calendar-days"}}
              @translatedAriaLabel={{if this.calendar "List" "Calendar"}}
              @translatedTitle={{if this.calendar "Show list" "Show calendar"}} />
          {{else}}
            <DButton class="btn-flat" @href={{this.listHref}} @icon="list" @translatedLabel="List"
              aria-current={{unless this.calendar "page"}} />
            <DButton class="btn-flat" @href={{this.calendarHref}} @icon="calendar-days" @translatedLabel="Calendar"
              aria-current={{if this.calendar "page"}} />
          {{/if}}
        </nav>
      </div>
    {{/if}}
  </template>
}
