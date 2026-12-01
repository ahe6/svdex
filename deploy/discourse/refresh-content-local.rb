# frozen_string_literal: true
# Idempotent local editorial fixtures. Never run or import these on production.
abort "Local content only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
actor = User.find_by!(username: "svdex")
updates = Category.find(SiteSetting.svdex_introductions_category_id)
discussion = Category.find_by!(slug: "discussion")
feedback = Category.find(SiteSetting.svdex_help_category_id)
rows = [
  ["svdex-research-release", "svdex-company", updates, %w[svdex finance], "SVDEX: company research and offering discovery, together", "The company directory now puts funding history beside company updates and offering terms. Start with [the Companies directory](/companies), open a profile, and follow it to see new posts in [Following](/latest?svdex_topics=following).\n\nA company’s bids and asks show nonbinding interest. Current fundraising rounds and their terms are listed under Offerings."],
  ["northstar-lab-update", "northstar", updates, %w[northstar hardware], "Northstar Instruments: optical platform reaches lab validation", "The optical instrument completed a week of repeated measurements on the same samples. We’re starting a second pass on a different bench to check whether the calibration procedure transfers between installations.\n\n[Northstar’s company profile](/company/northstar-instruments) has more on the team and the instrument."],
  ["svdex-fund-letter", "svdex-fund-i", updates, %w[svdex-fund-i finance], "SVDEX Opportunity Fund I: investment approach and fund timeline", "This quarter we’re looking at tools private-market teams use to collect company information and trace it back to primary sources. We’re spending more time with the people who maintain that data and less time looking at feature lists.\n\nThe [fund profile](/fund/svdex-fund-i) has our strategy, manager, and fund timeline."],
  ["research-checklist", "svdex", discussion, %w[finance], "What do you check before reading an offering's terms?", "I usually begin with the business, its funding history and the people involved, then compare the instrument and price.\n\nWhat belongs in a useful first-pass research checklist? How do you separate company-level information from terms that only apply to one financing?"],
  ["secondary-transfer-questions", "svdex", discussion, %w[finance], "Secondary share transfers: which questions should buyers ask?", "Transfer approvals, existing shareholder rights and the identity of the seller can matter as much as the headline price.\n\nWhat questions help uncover restrictions before someone spends time negotiating a secondary purchase? Please keep the discussion general and avoid posting private deal documents."],
  ["directory-feedback", "svdex", feedback, %w[community], "Which company profile fields are most useful for your research?", "We are refining company and fund profiles alongside the offering feed.\n\nTell us which facts help you decide what to read next, which labels are unclear, and where the mobile experience slows you down. For bugs, include the page and what you expected to happen."],
]
rows.each_with_index do |(key, username, category, tags, title, raw), index|
  user = User.find_by!(username: username)
  topic = TopicCustomField.find_by(name: "svdex_editorial_source", value: key)&.topic
  if topic
    raise "Editorial fixture changed owner or category" unless topic.user_id == user.id && topic.category_id == category.id
    PostRevisor.new(topic.first_post).revise!(actor, { title: title, raw: raw, category_id: category.id, tags: tags }, skip_validations: true)
  else
    topic = PostCreator.create!(user, title: title, raw: raw, category: category.id, tags: tags, skip_validations: true, skip_jobs: false).topic
    topic.custom_fields["svdex_editorial_source"] = key
    topic.save_custom_fields
  end
  # Stable, realistic ordering without manufacturing replies, views or interest.
  topic.update_columns(bumped_at: (index + 1).hours.ago)
  TopTopic.find_or_create_by!(topic: topic).update!(all_score: 50 - index)
  puts "Updated #{topic.relative_url}"
end
# Give the existing financing fixtures instrument-specific summaries rather
# than repeating each company's permanent profile description. Terms stay intact.
{
  "SVDEX — Pre-seed SAFE" => "A capped SAFE supporting the next phase of the SVDEX research platform.",
  "SVDEX — Convertible Note" => "Convertible debt with a valuation cap, conversion discount and annual interest.",
  "Northstar Instruments — 2030 Bond" => "Fixed-rate debt supporting optical instrument manufacturing and lab deployments.",
}.each do |title, summary|
  topic = Topic.find_by(title: title)
  next unless topic && DiscourseSvdex.offering_category_ids.include?(topic.category_id)
  topic.custom_fields["svdex_summary"] = summary
  topic.save_custom_fields
end
# Move existing native calendar topics to the dedicated Events category. Native
# PostRevisor preserves IDs, event data, RSVPs and links.
TopicCustomField.where(name: "svdex_event_source").includes(topic: :first_post).each do |field|
  topic = field.topic
  next unless topic && topic.category_id != SiteSetting.svdex_events_category_id
  PostRevisor.new(topic.first_post).revise!(actor, { category_id: SiteSetting.svdex_events_category_id }, skip_validations: true)
end
puts "Local editorial refresh complete; no records or financial indications removed or fabricated."
