# frozen_string_literal: true

module DiscourseSvdex
  module LaunchSections
    def self.configure!(actor)
      raise Discourse::InvalidAccess unless actor&.admin?
      categories = Category.where(slug: %w[topics news], parent_category_id: nil).to_a
      raise "Topics and News already exist as separate categories" if categories.many?
      category = categories.first || Category.new(user: actor)
      raise "Existing Topics category is restricted" if category.persisted? && category.read_restricted?
      category.assign_attributes(name: "Topics", slug: "topics", color: "456280", text_color: "FFFFFF")
      category.set_permissions("everyone" => :full) if category.new_record?
      category.save!
      category.update!(description: "Short posts and conversations about companies, people and private markets. Include a source or link related entities where relevant.")
      if defined?(DiscourseTopicVoting)
        SiteSetting.topic_voting_enabled = true
        SiteSetting.topic_voting_enable_vote_limits = false
        DiscourseTopicVoting::CategorySetting.find_or_create_by!(category: category)
      end
      SiteSetting.default_homepage = "svdex-securities"
    end
  end

  class NewsFeedController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: :page

    def page
      response.headers["Cache-Control"] = "private, no-store"
      redirect_to "#{Discourse.base_path}/latest?svdex_topics=1"
    end

    def index
      response.headers["Cache-Control"] = "private, no-store"
      category = Category.find_by(slug: "topics", parent_category_id: nil)
      return render_json_dump(items: [], more: false) unless category
      raise Discourse::NotFound unless guardian.can_see?(category)
      view = params[:view].presence || "latest"
      raise Discourse::InvalidParameters.new(:view) unless %w[latest top].include?(view)
      page = params[:page].presence || "1"
      raise Discourse::InvalidParameters.new(:page) unless page.to_s.match?(/\A[1-9]\d{0,4}\z/)

      scope = Topic.visible.secured(guardian).listable_topics.where(category_id: category.id, archetype: Archetype.default)
        .where.not(id: category.topic_id).joins(:first_post)
        .where(posts: { hidden: false, deleted_at: nil })
      query = params[:q].to_s.strip.first(120)
      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query)}%"
        scope = scope.where("topics.title ILIKE :pattern OR posts.raw ILIKE :pattern", pattern: pattern)
      end
      voting = defined?(::DiscourseTopicVoting) && SiteSetting.topic_voting_enabled && Category.can_vote?(category.id)
      if view == "top" && voting
        scope = scope.left_joins(:topic_vote_count).order(Arel.sql("COALESCE(topic_voting_topic_vote_count.votes_count, 0) DESC"))
      end
      scope = scope.order(created_at: :desc, id: :desc).includes(:category, first_post: { user: %i[user_option user_stat] })
      scope = scope.preload(:topic_vote_count) if voting
      topics = scope.offset((page.to_i - 1) * 25).limit(26).to_a
      more = topics.length > 25
      topics = topics.first(25)
      voted_ids = voting && current_user ? ::DiscourseTopicVoting::Vote.where(topic_id: topics.map(&:id), user_id: current_user.id).pluck(:topic_id).to_set : Set.new

      render_json_dump(category_id: category.id, can_create: guardian.can_create_topic_on_category?(category), more: more, page: page.to_i,
        items: topics.map { |topic|
          can_vote = voting && topic.can_vote?
          post = topic.first_post
          author = post.user
          author_name = author&.name.presence if SiteSetting.enable_names?
          author_visible = author && guardian.can_see_profile?(author)
          { id: topic.id, slug: topic.slug, title: topic.title, url: topic.relative_url, cooked: post.cooked,
            excerpt: topic.excerpt, date: topic.created_at,
            author_name: author_name || author&.username,
            author_url: (author.relative_url if author_visible),
            author: (BasicUserSerializer.new(author, scope: guardian, root: false).as_json if author_visible),
            replies: [topic.posts_count - 1, 0].max, can_vote: can_vote, voted: voted_ids.include?(topic.id),
            vote_count: can_vote ? topic.vote_count : nil }
        })
    end
  end
end
