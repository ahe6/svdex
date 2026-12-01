# frozen_string_literal: true
# Local layout fixtures for primary fundraising, secondary sales, and interest.
abort "Local setup only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
category = Category.find(SiteSetting.svdex_public_offerings_category_id)
private_category = Category.find(SiteSetting.svdex_private_offerings_category_id)
company = User.find_by!(username: "svdex-company")
actor = User.find_by!(username: "svdex", admin: true)
fixtures = [
  {
    source: "svdex-ordinary-shares", title: "SVDEX — Ordinary Shares",
    summary: "An existing shareholder is looking for a single buyer for ordinary shares.",
    raw: "An existing SVDEX shareholder is offering 10,000 ordinary shares at $12.50 per share. The seller would prefer to transfer the full block to one buyer.",
    fields: { svdex_deal_type: "secondary", svdex_terms: "$12.50 per share · 10,000 shares available", svdex_total_funding: "USD 2,000,000" },
  },
  {
    source: "svdex-series-a-preferred", title: "SVDEX — Series A Preferred",
    summary: "Preferred equity supporting company research, discovery and market-data expansion.",
    raw: <<~MARKDOWN,
      We’re expanding company coverage to include more private financings and giving issuers a way to keep their company information up to date. The round would support the research team and the tools it uses to maintain that coverage.

      See [recent updates](/latest) for examples of the information companies are sharing today.
    MARKDOWN
    exemption: "506c",
    fields: { svdex_total_funding: "USD 2,000,000", svdex_post_money_valuation_usd: "20000000", svdex_offering_size: "USD 5,000,000", svdex_minimum: "USD 25,000" },
  },
]
fixtures.each do |fixture|
  destination = fixture[:exemption] == "506c" ? category : private_category
  existing = TopicCustomField.find_by(name: "svdex_source_id", value: fixture[:source])
  topic = Topic.find_by(id: existing&.topic_id)
  unless topic
    post = PostCreator.create!(company, {
      title: fixture[:title], raw: fixture[:raw], category: destination.id,
      tags: %w[svdex finance] + Array(fixture[:exemption]), svdex_summary: fixture[:summary], guardian: actor.guardian,
      skip_validations: true, skip_jobs: false,
    }.merge(fixture[:fields]))
    topic = post.topic
    topic.custom_fields["svdex_source_id"] = fixture[:source]
    topic.save_custom_fields
  end
  raise "Unexpected category or author" unless topic.category_id == destination.id && topic.first_post.user_id == company.id
  updates = fixture[:fields].merge(raw: fixture[:raw], svdex_summary: fixture[:summary])
  if fixture[:exemption]
    updates[:tags] = (topic.tags.pluck(:name) - DiscourseSvdex::OfferingStructure::EXEMPTION_TAGS) + [fixture[:exemption]]
  end
  PostRevisor.new(topic.first_post).revise!(actor, updates, skip_validations: true, bypass_bump: true)
  puts "#{fixture[:title]}: #{topic.url}"
end

interest = Category.find_by!(slug: "interest", parent_category_id: nil, read_restricted: false)
[
  ["buy", "Looking to buy Northstar Instruments shares",
    "Terms: $8–$10 per share · Seeking up to 5,000 shares"],
  ["sell", "Exploring a sale of Northstar Instruments shares",
    "Terms: $12 per share · 3,000 shares available"],
].each do |side, title, raw|
  source = "northstar-#{side}-interest"
  topic = TopicCustomField.find_by(name: "svdex_source_id", value: source)&.topic

  if topic
    raise "Unexpected category or author" unless topic.category_id == interest.id && topic.first_post.user_id == company.id
    PostRevisor.new(topic.first_post).revise!(actor, { raw: raw }, skip_validations: true, bypass_bump: true) if topic.first_post.raw != raw
  else
    topic = PostCreator.create!(company, title: title, raw: raw, category: interest.id,
      tags: ["#{side}-interest"], skip_validations: true, skip_jobs: false).topic
    topic.custom_fields["svdex_source_id"] = source
    topic.save_custom_fields
  end
end
