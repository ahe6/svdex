# frozen_string_literal: true

module DiscourseSvdex
  class ProgramsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login only: [:apply]
    skip_before_action :check_xhr, only: :show

    def show
      render "default/empty"
    end

    def apply
      application = params.require(:accelerator_application).permit(:company, :website, :description, :goals)
      company = field!(application, :company, 100)
      website = field!(application, :website, 400, optional: true)
      description = field!(application, :description, 2000)
      goals = field!(application, :goals, 2000)

      RateLimiter.new(current_user, "svdex-accelerator-application", 3, 1.day, apply_limit_to_staff: true).performed!
      staff = Group.find(Group::AUTO_GROUPS[:staff])
      raw = [
        ["Company", company],
        ["Website", website],
        ["What are you building?", description],
        ["What would you like help with?", goals],
      ].filter_map do |label, value|
        next if value.blank?
        "**#{label}**\n\n#{value.lines.map { |line| "    #{line.chomp}" }.join("\n")}"
      end.join("\n\n")

      creator = PostCreator.new(current_user,
        title: "SVX Accelerator application from #{current_user.username}",
        raw: raw,
        archetype: Archetype.private_message,
        subtype: TopicSubtype.notify_moderators,
        target_group_names: staff.name)
      post = creator.create
      return render_json_error(creator.errors) unless post&.persisted?

      render_json_dump({ url: post.topic.relative_url }, status: :created)
    end

    private

    def field!(application, key, max, optional: false)
      value = application[key].to_s.strip
      raise Discourse::InvalidParameters.new(key) if (!optional && value.blank?) || value.length > max
      value
    end
  end
end
