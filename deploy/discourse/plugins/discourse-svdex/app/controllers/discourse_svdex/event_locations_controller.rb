# frozen_string_literal: true

module DiscourseSvdex
  class EventLocationsController < ::ApplicationController
    requires_plugin PLUGIN_NAME

    def index
      raise Discourse::NotFound unless SiteSetting.discourse_post_event_enabled

      category = Category.find(SiteSetting.svdex_events_category_id)
      guardian.ensure_can_see!(category)
      topics = Topic.visible.listable_topics.secured(guardian)
        .where(category_id: category.id, archetype: Archetype.default)
      locations = FeedViews.event_locations(topics).distinct.pluck(Arel.sql(FeedViews::EVENT_LOCATION_SQL))
      render_json_dump(locations: locations.compact.sort_by(&:downcase))
    end
  end
end
