# frozen_string_literal: true
abort "Local setup only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"

unless ENV["SVDEX_EVENT_CONTENT_ONLY"] == "1"
  require_relative "native-defaults"
  SvdexNativeDefaults.apply!(:events)
  SiteSetting.discourse_post_event_allowed_on_groups = "1|2|10"
end
actor = User.find_by!(username: "svdex")
category = Category.find(SiteSetting.svdex_events_category_id)
timezone = "Asia/Shanghai"
today = Time.current.in_time_zone(timezone)

# Refresh only the events created by this local fixture script.
fixtures = [
  ["svdex-community-qa", "SVDEX Community Q&A", 1, 17, 30, "Online",
    "Bring questions about following a company, reading offering terms, or posting nonbinding interest. We’ll walk through those flows and leave time for questions."],
  ["svdex-founder-roundtable", "Founder Roundtable on Early Financing", 4, 12, 60, "Palo Alto, CA",
    "Founders will compare how they financed their first hires and prototypes. Bring a question about grants, customer deposits, or a first equity round."],
  ["svdex-secondary-workshop", "Secondary Transactions Workshop", 7, 15, 90, "San Francisco, CA",
    "The Bay Area Private Markets Network will walk through a private-share transfer, from the first buyer and seller conversation through company approvals and closing paperwork.", "standalone"],
  ["svdex-research-office-hours", "Private Company Research Office Hours", -3, 10, 45, "Online",
    "A working session on tracing company milestones, comparing public sources, and recording the evidence behind a research note."],
  ["reticle-pilot-line-tour", "Reticle Materials pilot line walkthrough", 9, 11, 45, "Fremont, CA",
    "Amara Okafor will walk through the Fremont pilot line and show how a power electronics package goes from a small qualification run to a production decision."],
  ["harborlight-battery-financing", "Harborlight battery project underwriting session", 13, 16, 60, "Online",
    "Theo Raman will use a standalone battery project to show how developers compare dispatch assumptions, lender terms, and downside cases."],
  ["keelwind-field-debrief", "Keelwind shipyard pilot debrief", -8, 14, 45, "Oakland, CA",
    "Iris Navarro shares what the inspection team learned from its first weld passes and how it chose the next inspection routes."],
]

fixtures.each do |source_key, title, days, hour, duration, location, description, status|
  starts_at = today.advance(days: days).change(hour: hour)
  ends_at = starts_at + duration.minutes
  raw = <<~MD
    #{description}

    [event start="#{starts_at.strftime('%Y-%m-%d %H:%M')}" end="#{ends_at.strftime('%Y-%m-%d %H:%M')}" timezone="#{timezone}" status="#{status || "public"}" name="#{title}" location="#{location}"]
    [/event]
  MD

  topic = TopicCustomField.find_by(name: "svdex_event_source", value: source_key)&.topic
  if topic
    revision = { raw: raw }
    revision[:category_id] = category.id if topic.category_id != category.id
    if topic.first_post.raw != raw || revision.key?(:category_id)
      PostRevisor.new(topic.first_post).revise!(actor, revision, skip_validations: true, bypass_bump: true)
    end
  else
    topic = Topic.transaction do
      post = PostCreator.create!(actor, title: title, raw: raw,
        category: category.id, tags: ["community"], skip_validations: true, skip_jobs: true)
      post.topic.custom_fields["svdex_event_source"] = source_key
      post.topic.save_custom_fields
      post.topic
    end
  end

  event = topic.first_post.reload.event
  raise "Native event was not scheduled: #{title}" unless event&.original_starts_at == starts_at
  raise "Native event location was not saved: #{title}" unless event.location == location
  attendees = case source_key
  when "svdex-community-qa" then %w[maya-chen daniel-park]
  when "reticle-pilot-line-tour" then %w[iris_navarro nadia_serrano]
  when "harborlight-battery-financing" then %w[theo_raman julian_ortega]
  else []
  end
  if attendees.any?
    invitees = DiscourseEvents::Events::Invitee
    User.where(username: attendees).find_each do |user|
      invitees.find_or_create_by!(post_id: event.id, user_id: user.id) { |invitee| invitee.status = invitees.statuses[:going] }
    end
  end
  puts "#{title} (#{starts_at.to_fs(:db)}): #{topic.relative_url}"
end
