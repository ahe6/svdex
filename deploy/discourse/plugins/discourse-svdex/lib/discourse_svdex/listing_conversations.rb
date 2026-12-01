# frozen_string_literal: true

module DiscourseSvdex
  module ListingConversations
    # Historical offers remain native private topics with their original audience.
    module ParticipantPermissions
      def can_invite_to?(object, groups = nil)
        return false if ListingConversations.historical_offer?(object)
        super
      end

      def can_invite_group_to_private_message?(group, topic)
        return false if ListingConversations.historical_offer?(topic)
        super
      end
    end

    def self.historical_offer?(object)
      object.is_a?(Topic) && object.private_message? &&
        object.custom_fields["svdex_listing_conversation_kind"] == "offer"
    end

    def self.chat_recipient(topic, guardian)
      return unless defined?(::Chat) && SiteSetting.chat_enabled && guardian.user&.user_option&.chat_enabled
      return unless topic&.visible? && topic.regular? && !topic.closed? && !topic.archived?
      return unless topic.first_post && !topic.first_post.hidden && guardian.can_see_topic?(topic)
      return unless FinancialSubmissions.visible_offering?(topic, guardian) || MarketTopicsController.interest_topic?(topic)

      author = topic.user
      return unless can_message?(author, guardian) && Guardian.new(author).can_see_topic?(topic)

      author
    end

    def self.can_message?(recipient, guardian)
      defined?(::Chat) && SiteSetting.chat_enabled && guardian.user&.user_option&.chat_enabled &&
        recipient&.active? && recipient.id != guardian.user.id &&
        guardian.can_chat? && guardian.can_direct_message? && guardian.recipient_can_chat?(recipient) &&
        guardian.recipient_allows_direct_messages?(recipient)
    end
  end
end
