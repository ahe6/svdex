import Component from "@glimmer/component";
import { service } from "@ember/service";
import BulkSelectCheckbox from "discourse/components/topic-list/bulk-select-checkbox";
import TopicLink from "discourse/components/topic-list/topic-link";
import TopicStatus from "discourse/components/topic-status";
import DUserLink from "discourse/ui-kit/d-user-link";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dNumber from "discourse/ui-kit/helpers/d-number";
import moment from "moment";
import { isEventsCategory } from "../lib/svdex-feed-views";
import { isCategoryListPath } from "../lib/svdex-offering-categories";

const EventPoster = <template>
  <span class="svdex-event-poster">
    {{#if @topic.creator.avatar_template}}
      <DUserLink @user={{@topic.creator}}>{{dAvatar @topic.creator imageSize="medium" loading="lazy"}}</DUserLink>
    {{/if}}
  </span>
</template>;

export class EventPosterBeforeLink extends Component {
  @service router;
  @service siteSettings;

  get visible() {
    const category = this.args.outletArgs.topic.category;
    return isEventsCategory(category, this.siteSettings) && isCategoryListPath(category, this.router.currentURL.split("?")[0]);
  }

  <template>{{#if this.visible}}<EventPoster @topic={{@outletArgs.topic}} />{{/if}}</template>
}

export const EventDescription = <template>
  {{#if @topic.svdex_event_description}}
    <a class="topic-excerpt svdex-event-description" href={{@topic.url}}>{{@topic.svdex_event_description}}</a>
  {{/if}}
</template>;

class EventFacts extends Component {
  get localDate() {
    const { event_starts_at: start, event_all_day: allDay, event_show_local_time: localTime, event_timezone: timezone } = this.args.topic;
    if (!start) return;
    if (allDay) return moment(start, "YYYY-MM-DD");
    return moment.utc(start).tz((localTime && timezone) || moment.tz.guess());
  }

  get date() {
    const date = this.localDate;
    return date?.format(date.year() === moment().year() ? "MMM D" : "ll");
  }

  get weekday() {
    const date = this.localDate;
    return date?.year() === moment().year() ? date.format("ddd") : null;
  }

  get fullDate() {
    return this.localDate?.format(this.args.topic.event_all_day ? "LL" : "LLL z");
  }

  get time() {
    if (!this.args.topic.event_all_day) return this.localDate?.format("LT");
  }
}

export class EventStartTime extends EventFacts {
  <template>
    {{#if this.date}}
      <time datetime={{@topic.event_starts_at}} title={{this.fullDate}}>{{this.date}}{{#if this.time}}, {{this.time}}{{/if}}</time>
    {{/if}}
  </template>
}

export const EventDateHeader = <template><th scope="col" class="topic-list-data svdex-event-fact-header svdex-event-date">Date</th></template>;
export const EventLocationHeader = <template><th scope="col" class="topic-list-data svdex-event-fact-header svdex-event-location">Location</th></template>;
export const EventGoingHeader = <template><th scope="col" class="topic-list-data svdex-event-fact-header svdex-event-going">Going</th></template>;

export class EventDateCell extends EventFacts {
  <template>
    <td class="topic-list-data svdex-event-date">
      {{#if this.date}}
        <time datetime={{@topic.event_starts_at}} title={{this.fullDate}}>
          {{#let this.time as |time|}}
            <span class="svdex-event-day">{{#if this.weekday}}<span class="svdex-event-weekday">{{this.weekday}}, </span>{{/if}}{{this.date}}{{#if time}},{{/if}}</span>
            {{#if time}}<span class="svdex-event-time">{{time}}</span>{{/if}}
          {{/let}}
        </time>
      {{else}}<span aria-label="Date unavailable">—</span>{{/if}}
    </td>
  </template>
}

export const EventLocationCell = <template>
  <td class="topic-list-data svdex-event-location">
    {{#if @topic.svdex_event_location}}{{@topic.svdex_event_location}}
    {{else}}<span aria-label="Location unavailable">—</span>{{/if}}
  </td>
</template>;

class EventGoingCount extends Component {
  get known() { return this.args.count != null; }

  <template>
    {{#if this.known}}<span class="svdex-event-going-count">{{dNumber @count noTitle="true"}}</span>
    {{else}}<span role="img" aria-label="RSVP count unavailable">—</span>{{/if}}
  </template>
}

export const EventGoingCell = <template>
  <td class="topic-list-data svdex-event-going"><EventGoingCount @count={{@topic.svdex_event_going_count}} /></td>
</template>;

export class EventAgendaRow extends EventFacts {
  <template>
    <td class="topic-list-data svdex-event-agenda-cell">
      <article class="svdex-event-agenda">
        <EventPoster @topic={{@topic}} />
        <div class="svdex-event-agenda-main">
          <div class="main-link svdex-event-agenda-title" role="heading" aria-level="2">
            {{#if @outletArgs.bulkSelectEnabled}}
              <BulkSelectCheckbox @isSelected={{@outletArgs.isSelected}} @onToggle={{@outletArgs.onBulkSelectToggle}} @topic={{@topic}} />
            {{/if}}
            <TopicStatus @context="topic-list" @topic={{@topic}} />
            <TopicLink class="raw-link raw-topic-link" @topic={{@topic}} />
            {{#if @topic.unseen}}<span class="badge-notification new-topic"></span>{{/if}}
          </div>
          {{#if (or this.date @topic.svdex_event_location)}}
            <div class="svdex-event-agenda-meta">
              <EventStartTime @topic={{@topic}} />
              {{#if @topic.svdex_event_location}}
                <span class="svdex-event-location"><span class="sr-only">Location</span>{{@topic.svdex_event_location}}</span>
              {{/if}}
            </div>
          {{/if}}
        </div>
        <div class="svdex-event-going">
          <span class="sr-only">Going</span>
          <EventGoingCount @count={{@topic.svdex_event_going_count}} />
        </div>
      </article>
    </td>
  </template>
}
