# frozen_string_literal: true
abort "Local only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
Middleware::AnonymousCache.disable_anon_cache
def feed_assert!(value, message)
  raise message unless value
  puts "PASS #{message}"
end
Topic.transaction do
  actor = User.find_by!(username: "svdex")
  discussion = Category.find_by!(slug: "discussion")
  events = Category.find(SiteSetting.svdex_events_category_id)
  create = ->(category, title, tags: [], **fields) do
    tags |= ["506c"] if category.id == SiteSetting.svdex_public_offerings_category_id.to_i
    tags |= ["506b"] if category.id == SiteSetting.svdex_private_offerings_category_id.to_i
    PostCreator.create!(actor, title: "#{title} #{SecureRandom.hex(5)}", raw: "Details for this community research topic.",
      category: category.id, tags: tags, skip_validations: true, skip_jobs: true, **fields).topic
  end
  old, fresh = create.call(discussion, "Older research"), create.call(discussion, "New research")
  old.update_columns(created_at: 3.days.ago, bumped_at: Time.current)
  fresh.update_columns(created_at: 1.day.ago, bumped_at: 1.day.ago)
  select = ->(list, ids) { list.topics.map(&:id) & ids }
  ids = [old.id, fresh.id]
  feed_assert!(select.call(TopicQuery.new(nil, category: discussion.id, svdex_view: "latest").list_latest, ids) == [fresh.id, old.id], "Latest uses creation date even when an older topic gets activity")
  feed_assert!(select.call(TopicQuery.new(nil, category: discussion.id, svdex_view: "activity").list_latest, ids) == ids, "Activity uses native bumped-at order")
  feed_assert!(select.call(TopicQuery.new(nil, category: discussion.id).list_latest, ids) == ids, "Discussion defaults to Activity")
  updates = Category.find(SiteSetting.svdex_introductions_category_id)
  older_update, fresh_update = create.call(updates, "Older company update"), create.call(updates, "Fresh company update")
  older_update.update_columns(created_at: 3.days.ago, bumped_at: Time.current)
  fresh_update.update_columns(created_at: 1.day.ago, bumped_at: 1.day.ago)
  feed_assert!(select.call(TopicQuery.new(nil).list_latest, [older_update.id, fresh_update.id]) == [fresh_update.id, older_update.id], "Updates Latest uses publication order after replies")
  guest = ActionDispatch::Integration::Session.new(Rails.application)
  guest.host! "localhost"
  dated = lambda do |label, start, finish, category = events|
    topic = create.call(category, label)
    event = DiscourseEvents::Events::Event.create!(id: topic.first_post.id, original_starts_at: start, original_ends_at: finish)
    event.event_dates.create!(starts_at: start, ends_at: finish)
    topic
  end
  ongoing = dated.call("Research office hours", 1.hour.ago, 1.hour.from_now)
  soon = dated.call("Near event", 2.hours.from_now, 3.hours.from_now)
  later = dated.call("Later event", 2.days.from_now, 2.days.from_now + 1.hour)
  recent = dated.call("Recent event", 1.day.ago, 1.day.ago + 1.hour)
  older = dated.call("Older event", 3.days.ago, 3.days.ago + 1.hour)
  private_event = dated.call("Restricted event", 1.hour.from_now, 2.hours.from_now, Category.find(SiteSetting.svdex_private_offerings_category_id))
  public_offer = create.call(Category.find(SiteSetting.svdex_public_offerings_category_id), "Public directory security")
  unlisted_offer = create.call(public_offer.category, "Unlisted directory security")
  unlisted_offer.update!(visible: false)
  parent_id = SiteSetting.svdex_listings_category_id
  security_ids = [public_offer.id, private_event.id, unlisted_offer.id]
  [nil, actor].each do |viewer|
    securities = TopicQuery.new(viewer, category: parent_id, svdex_view: "directory").list_latest
    feed_assert!(select.call(securities, security_ids) == [public_offer.id], "Securities exposes only visible public offerings to #{viewer ? 'staff' : 'guests'}")
  end
  explicit_debt = create.call(public_offer.category, "A SAFE title with an explicitly saved instrument", svdex_instrument_type: "debt")
  legacy_bond = create.call(public_offer.category, "Legacy bond")
  private_bond = create.call(private_event.category, "Restricted bond")
  guest.get "/c/offerings/#{parent_id}/l/latest.json", params: { svdex_security: "debt" }
  visible_ids = guest.response.parsed_body.dig("topic_list", "topics").map { |topic| topic["id"] }
  scenario_ids = [explicit_debt.id, legacy_bond.id, private_bond.id]
  feed_assert!(guest.response.status == 200 && (visible_ids & scenario_ids).sort == [explicit_debt.id, legacy_bond.id].sort,
    "Security filters by the saved or legacy instrument and preserves private offering access")
  guest.get "/c/offerings/#{parent_id}/l/latest.json", params: { svdex_security: "unknown" }
  feed_assert!(guest.response.status == 400, "Security rejects unsupported instruments")

  public_secondary = create.call(public_offer.category, "Public shareholder resale", svdex_deal_type: "secondary", svdex_instrument_type: "equity")
  private_secondary = create.call(private_event.category, "Restricted shareholder resale", svdex_deal_type: "secondary")
  deal_ids = [public_offer.id, public_secondary.id, private_secondary.id]
  parent_feed = "/c/offerings/#{parent_id}/l/latest.json"
  guest.get parent_feed
  feed_assert!(guest.response.status == 200 &&
    (guest.response.parsed_body.dig("topic_list", "topics").map { |topic| topic["id"] } & deal_ids) == [public_offer.id],
    "Default Deals lists offerings and excludes secondary sales")
  guest.get parent_feed, params: { svdex_deal_type: "secondary", svdex_security: "equity" }
  secondary_response = guest.response.parsed_body.dig("topic_list", "topics")
  feed_assert!(guest.response.status == 200 && (secondary_response.map { |topic| topic["id"] } & deal_ids) == [public_secondary.id] &&
    secondary_response.find { |topic| topic["id"] == public_secondary.id }.dig("svdex_listing", "deal_type") == "secondary",
    "Secondaries accepts native filters and preserves visibility for guests")
  staff_secondaries = TopicQuery.new(actor, category: parent_id, svdex_deal_type: "secondary").list_latest
  feed_assert!(select.call(staff_secondaries, deal_ids).sort == [public_secondary.id, private_secondary.id].sort,
    "Members with access see private secondary sales in the same view")

  interest = Category.find_by!(slug: "interest", parent_category_id: nil)
  buy = create.call(interest, "Looking to buy shares", tags: ["buy-interest"])
  sell = create.call(interest, "Looking to sell shares", tags: ["sell-interest"])
  side_ids = [buy.id, sell.id, *deal_ids]
  [nil, actor].each do |viewer|
    bids = TopicQuery.new(viewer, category: interest.id, svdex_interest_side: "buy").list_latest
    asks = TopicQuery.new(viewer, category: interest.id, svdex_interest_side: "sell").list_latest
    expected_asks = [sell.id, public_secondary.id]
    expected_asks << private_secondary.id if viewer
    feed_assert!(select.call(bids, side_ids) == [buy.id] && select.call(asks, side_ids).sort == expected_asks.sort,
      "Bids and Asks separate interest and preserve secondary listing access for #{viewer ? 'staff' : 'guests'}")
  end
  guest.get "#{interest.url}/l/latest.json", params: { svdex_interest_side: "sell" }
  asks_ids = guest.response.parsed_body.dig("topic_list", "topics").map { |topic| topic["id"] }
  feed_assert!(guest.response.status == 200 && (asks_ids & side_ids).sort == [sell.id, public_secondary.id].sort,
    "The Asks URL lists only public asks and public secondary listings for guests")

  feed_assert!(PostRevisor.new(public_secondary.first_post).revise!(actor, svdex_deal_type: "offering") &&
    public_secondary.reload.custom_fields["svdex_deal_type"] == "offering",
    "Existing deals can change their saved type")
  guest.get parent_feed, params: { svdex_deal_type: "invalid" }
  feed_assert!(guest.response.status == 400, "Deals rejects unsupported types")

  guest.get "#{interest.url}/l/latest.json", params: { tags: "buy-interest", match_all_tags: true }
  visible_ids = guest.response.parsed_body.dig("topic_list", "topics").map { |topic| topic["id"] }
  feed_assert!(guest.response.status == 200 && (visible_ids & [buy.id, sell.id]) == [buy.id],
    "Native interest category links still support tag filtering")
  all = [ongoing, soon, later, recent, older, private_event].map(&:id)
  upcoming = TopicQuery.new(nil, category: events.id).list_latest
  feed_assert!(select.call(upcoming, all) == [ongoing.id, soon.id, later.id], "Upcoming includes ongoing events and orders by native start date")
  one_upcoming = TopicQuery.new(nil, category: events.id, per_page: 1).list_latest
  all_upcoming = TopicQuery.new(nil, category: events.id, limit: false).list_latest
  feed_assert!(one_upcoming.topics.one? && one_upcoming.topics.first.attributes["svdex_catalog_count"].to_i == all_upcoming.topics.size,
    "Upcoming count applies the date filter and counts beyond the first page")
  past = TopicQuery.new(nil, category: events.id, svdex_view: "past").list_latest
  feed_assert!(select.call(past, all) == [recent.id, older.id], "Past excludes ongoing/future events and orders newest event first")
  guest.get "#{events.url}/l/latest.json?svdex_view=past"
  feed_assert!(guest.response.status == 200 && (guest.response.parsed_body.dig("topic_list", "topics").map { |t| t["id"] } & all) == [recent.id, older.id], "event view URLs preserve native anonymous permissions")
  all_past = TopicQuery.new(nil, category: events.id, svdex_view: "past", limit: false).list_latest
  feed_assert!(guest.response.parsed_body.dig("topic_list", "svdex_catalog_count") == all_past.topics.size,
    "Past count is serialized from the filtered list")
  guest.get "/filter.json", params: { q: "order:created" }
  exported = guest.response.parsed_body.dig("topic_list", "topics").map { |topic| topic["id"] }
  feed_assert!((all - [private_event.id] - exported).empty? && exported.exclude?(private_event.id),
    "Native guest export feed includes past and upcoming events while excluding restricted topics")
  raise ActiveRecord::Rollback
end
puts "Feed view checks complete; scenario records rolled back."
