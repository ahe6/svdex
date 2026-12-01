# frozen_string_literal: true

module DiscourseSvdex
  module Prototypes
    module TopicLogos
      def self.install!(plugin)
        Topic.attr_accessor :svdex_organization_logo

        TopicList.on_preload do |topics, _list|
          candidates = topics.select do |topic|
            topic.archetype == Archetype.default && DiscourseSvdex.offering_category?(topic.category_id)
          end
          next if candidates.empty? || !CompanyProfileRecord.table_exists?

          tags_by_topic = TopicTag.where(topic_id: candidates.map(&:id)).pluck(:topic_id, :tag_id).group_by(&:first)
          tag_ids = tags_by_topic.values.flatten(1).map(&:last).uniq
          next if tag_ids.empty?

          profiles = CompanyProfileRecord.where(listed: true, kind: %w[companies funds])
            .where("facts->>'company_tag_id' IN (?)", tag_ids.map(&:to_s))
            .includes(:logo_upload).group_by { |profile| profile.facts["company_tag_id"].to_i }

          candidates.each do |topic|
            matches = tags_by_topic.fetch(topic.id, []).flat_map { |_, tag_id| profiles.fetch(tag_id, []) }.uniq
            next unless matches.one?

            logo = matches.first.logo_upload
            topic.svdex_organization_logo = logo.url if logo && !logo.secure?
          end
        end

        plugin.add_to_serializer(:topic_list_item, :svdex_organization_logo,
          include_condition: -> { object.svdex_organization_logo.present? }) do
          object.svdex_organization_logo
        end
      end
    end
  end
end
