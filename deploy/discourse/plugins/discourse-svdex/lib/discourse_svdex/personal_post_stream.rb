# frozen_string_literal: true

module DiscourseSvdex
  module PersonalPostStream
    class Context < ActiveSupport::CurrentAttributes
      attribute :personal_posts
    end

    def self.install!(plugin)
      UserActionsController.around_action(only: :index) do |controller, action|
        # The native All activity route combines authored topics and replies.
        post_filter = [UserAction::NEW_TOPIC, UserAction::REPLY].map(&:to_s)
        filter = controller.params[:filter].to_s.split(",").sort
        Context.set(personal_posts: filter == post_filter) { action.call }
      end

      plugin.register_modifier(:user_action_stream_builder) do |builder|
        if Context.personal_posts && (category = MarketTopicsController.public_category)
          category_ids = [category.id, DealVisibility.private_asks(category)&.id].compact
          builder.where(<<~SQL, market_category_ids: category_ids, market_tags: MarketTopicsController::TAGS.values)
            NOT EXISTS (
              SELECT 1 FROM topic_tags
              JOIN tags ON tags.id = topic_tags.tag_id
              WHERE topic_tags.topic_id = t.id AND t.category_id IN (:market_category_ids)
                AND tags.name IN (:market_tags)
            )
          SQL
        end
        builder
      end
    end
  end
end
