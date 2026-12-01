# frozen_string_literal: true
module DiscourseSvdex
  # Keep native permissions and ranking while selecting the records for each feed.
  module FeedViews
    module InterestSides
      def default_results(options = {})
        side = options.fetch(:svdex_interest_side, @options[:svdex_interest_side]).presence
        return super unless side

        category_id = get_category_id(options.fetch(:category, @options[:category]))
        return super unless Category.exists?(id: category_id, slug: "interest", parent_category_id: nil, read_restricted: false)
        raise Discourse::InvalidParameters.new(:svdex_interest_side) unless %w[buy sell].include?(side)

        # Broaden only the category selection for Asks. Core still applies
        # Guardian, visibility, search, tag and pagination rules to every row.
        results = side == "sell" ? super(options.merge(category: nil)) : super
        @options[:category_id] = category_id
        tag_ids = DiscourseTagging.visible_tags(@guardian).where(name: "#{side}-interest").select(:id)
        interests = Topic.where(category_id: category_id, id: TopicTag.where(tag_id: tag_ids).select(:topic_id))
        if side == "sell"
          secondary_ids = TopicCustomField.where(name: DiscourseSvdex::DEAL_TYPE_FIELD, value: "secondary").select(:topic_id)
          interests = interests.or(Topic.where(category_id: DiscourseSvdex.offering_category_ids, id: secondary_ids))
        end
        results.where(id: interests.select(:id))
      end
    end

    def self.preloaded_event(topic)
      return unless SiteSetting.discourse_post_event_enabled
      return unless topic.category_id == SiteSetting.svdex_events_category_id.to_i
      return unless topic.association(:first_post).loaded?

      post = topic.first_post
      post.event if post&.respond_to?(:event) && post.association(:event).loaded?
    end

    EVENT_LOCATION_TEXT_SQL = "regexp_replace(discourse_post_event_events.location, '^[[:space:]]+|[[:space:]]+$', '', 'g')"
    EVENT_LOCATION_SQL = "CASE WHEN #{EVENT_LOCATION_TEXT_SQL} ~* '^http[s]{0,1}://' THEN 'Online' ELSE NULLIF(#{EVENT_LOCATION_TEXT_SQL}, '') END"

    def self.event_locations(topics)
      event = DiscourseEvents::Events::Event
      event.visible.joins(:post).where(status: [event.statuses[:public], event.statuses[:standalone]])
        .where(posts: { post_number: 1, deleted_at: nil, hidden: false, topic_id: topics.reselect("topics.id") })
        .where.not(location: [nil, ""])
    end

    def self.with_going_counts(topics)
      event_posts = Post.where(post_number: 1, deleted_at: nil).where("posts.topic_id = topics.id")
      counts = DiscourseEvents::Events::Invitee.with_status(:going).except(:includes)
        .where(post_id: event_posts.select(:id)).select("COUNT(*)")
      topics = topics.select("topics.*") if topics.select_values.empty?
      topics.select("(#{counts.to_sql}) AS svdex_event_going_count")
    end

    def self.install!(plugin)
      plugin.add_to_serializer(:listable_topic, :svdex_event_location, include_condition: -> do
        event = FeedViews.preloaded_event(object)
        (event&.public? || event&.standalone?) && event.location.present?
      end) do
        location = object.first_post.event.location.strip
        location.match?(%r{\Ahttps?://}i) ? "Online" : location
      end
      plugin.add_to_serializer(:listable_topic, :svdex_event_going_count, include_condition: -> do
        event = FeedViews.preloaded_event(object)
        event && !event.standalone? && object.has_attribute?(:svdex_event_going_count) &&
          scope.can_display_invitee_details?(event)
      end) { object[:svdex_event_going_count].to_i }
      plugin.add_to_serializer(:listable_topic, :svdex_event_description, include_condition: -> do
        event = FeedViews.preloaded_event(object)
        event && (event.public? || event.standalone? || scope.user&.id == object.user_id) &&
          !object.first_post.hidden?
      end) do
        fragment = Nokogiri::HTML5.fragment(object.first_post.cooked)
        fragment.css(".discourse-post-event").remove
        Nokogiri::HTML5.fragment(PrettyText.excerpt(fragment.to_html, 230)).text.squish.presence
      end
      TopicQuery.add_custom_filter(:svdex_event_location) { |results, _query| results }
      TopicQuery.add_custom_filter(:svdex_view) { |results, _query| results }
      TopicQuery.add_custom_filter(:svdex_deal_type) { |results, _query| results }
      TopicQuery.add_custom_filter(:svdex_interest_side) { |results, _query| results }
      TopicQuery.prepend(InterestSides)
      plugin.register_modifier(:topic_query_create_list_topics) do |topics, options, query|
        opts = query.options.merge(options)
        category_id = opts[:category_id].to_i
        events = category_id.positive? && category_id == SiteSetting.svdex_events_category_id.to_i
        view = opts[:svdex_view].presence&.to_s
        if DiscourseSvdex.offering_category?(category_id) && view != "directory"
          topics = DealVisibility.classified_offerings(topics)
          deal_type = opts[:svdex_deal_type].presence || "offering"
          raise Discourse::InvalidParameters.new(:svdex_deal_type) unless DiscourseSvdex::DEAL_TYPES.include?(deal_type)
          secondaries = TopicCustomField.where(name: DiscourseSvdex::DEAL_TYPE_FIELD, value: "secondary").select(:topic_id)
          topics = deal_type == "secondary" ? topics.where(id: secondaries) : topics.where.not(id: secondaries)
        end
        if view == "directory"
          if DiscourseSvdex::SecuritiesDirectory.available?(category_id)
            public_category = DiscourseSvdex::SecuritiesDirectory.public_category
            topics = public_category ? topics.where(category_id: public_category.id, visible: true, archetype: Archetype.default) : topics.none
          else
            raise Discourse::InvalidParameters.new(:svdex_view)
          end
          view = "latest"
        end
        raise Discourse::InvalidParameters.new(:svdex_view) if view && !%w[latest activity upcoming past mine].include?(view)
        if events && SiteSetting.discourse_post_event_enabled && %w[latest top].include?(opts[:filter].to_s)
          if (location = opts[:svdex_event_location].presence)
            unless location.is_a?(String) && location.length <= DiscourseEvents::Events::Event::MAX_LOCATION_LENGTH && !location.include?("\0")
              raise Discourse::InvalidParameters.new(:svdex_event_location)
            end
            matching_locations = FeedViews.event_locations(Topic.where(category_id: category_id)).where("#{EVENT_LOCATION_SQL} = ?", location)
            topics = topics.where(id: matching_locations.select("posts.topic_id"))
          end
          view ||= "upcoming"
          raise Discourse::InvalidParameters.new(:svdex_view) unless %w[upcoming past mine].include?(view)
          native = DiscourseEvents::Events::TopicsFilter
          if view == "mine"
            user = query.guardian.user
            next topics.none unless user
            hosted = native.filter_by_state(topics.where(user_id: user.id), ["any"])
            attending = native.filter_by_attendee(topics, ["me"], query.guardian)
            topics = hosted.or(attending)
          else
            topics = native.filter_by_state(topics, view == "past" ? ["past"] : ["upcoming", "ongoing"])
          end
          # Disable native activity pin promotion; event order is chronological.
          options[:order] = "created"
          FeedViews.with_going_counts(native.order_by_start(topics.reorder(nil), view == "upcoming" ? "ASC" : "DESC"))
            .order("topics.id DESC")
            .preload(first_post: :event)
        elsif SiteSetting.discourse_post_event_enabled && opts[:filter].to_s == "filter" &&
              (%w[created-by:me event:any] - opts[:q].to_s.split).empty?
          topics.preload(first_post: :event)
        elsif opts[:filter].to_s == "latest"
          discussion = Category.find_by(id: category_id)&.slug == "discussion"
          view ||= discussion || category_id.zero? ? "activity" : "latest"
          raise Discourse::InvalidParameters.new(:svdex_view) unless %w[latest activity].include?(view)
          # Explicit native column sorts still work outside the dedicated tabs.
          if opts[:order].blank? && view == "latest"
            options[:order] = "created"
            topics.reorder("topics.created_at DESC, topics.id DESC")
          elsif opts[:order].blank? && view == "activity"
            topics.reorder("topics.bumped_at DESC, topics.id DESC")
          else
            topics
          end
        else
          topics
        end
      end
    end
  end
end
