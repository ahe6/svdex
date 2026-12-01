# frozen_string_literal: true
abort "Local verification only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
Middleware::AnonymousCache.disable_anon_cache

def assert!(condition, message)
  raise message unless condition
  puts "PASS #{message}"
end
parent = Category.find(SiteSetting.svdex_listings_category_id)
category = Category.find(SiteSetting.svdex_private_offerings_category_id)
group = Group.find_by!(name: SiteSetting.svdex_private_offerings_group_name)
badge = Badge.find_by!(name: "Private Access")
assert!(category.parent_category_id == parent.id && category.read_restricted?, "private offerings is a secured child category")
assert!(!group.public_admission && !group.allow_membership_requests, "private membership is invitation-only")
assert!(category.topic_posting_review_mode == parent.topic_posting_review_mode, "private offerings preserve topic review")

User.transaction do
  create_user = -> { User.create!(username: "private_check_#{SecureRandom.hex(3)}", email: "#{SecureRandom.hex(8)}@example.invalid", password: SecureRandom.hex(24), active: true, approved: true, trust_level: 1) }
  member, outsider = create_user.call, create_user.call
  group.add(member)
  assert!(UserBadge.exists?(user: member, badge: badge), "private access achievement follows group invitation")
  assert!(!outsider.guardian.can_see?(category) && !Guardian.new.can_see?(category) && member.guardian.can_see?(category), "only invited members and staff can see the private category")
  public_tag = Tag.find_by!(name: "svdex")
  title = "Restricted offering #{SecureRandom.hex(4)} — Note"
  topic = PostCreator.create!(Discourse.system_user, title: title, raw: "Company development and privately shared offering terms for invited members.", category: category.id, tags: [public_tag.name, "finance", "506b"], skip_validations: true, skip_jobs: true,
    svdex_summary: "Private capital for business development", svdex_interest_rate: "8% annually", svdex_post_money_valuation_usd: "10000000").topic
  assert!(topic.custom_fields["svdex_interest_rate"] == "8% annually" && DiscourseSvdex.listing?(topic), "private topics preserve structured offering fields")
  [nil, outsider, member].each do |viewer|
    visible = viewer == member
    guardian = Guardian.new(viewer)
    site = SiteSerializer.new(Site.new(guardian), scope: guardian, root: false).as_json.deep_stringify_keys
    assert!(site["svdex_private_access_available"] == true &&
      site.key?("svdex_private_offerings_category_id") == visible &&
      site["categories"].any? { |record| record["id"] == category.id } == visible,
      "native site data shares the restricted category only with authorized members")
    ids = TopicQuery.new(viewer, per_page: 100, category: parent.id).list_latest.topics.map(&:id)
    assert!(ids.include?(topic.id) == visible, "combined Offerings feed respects #{viewer == member ? 'invited' : viewer ? 'ordinary member' : 'guest'} visibility")
    assert!(DiscourseSvdex::CompanyDirectory.offering_scope(guardian).exists?(id: topic.id) == visible, "company counts and profiles use the same permitted offering scope")
    result = TopicListItemSerializer.new(topic, scope: guardian, root: false).as_json if visible
    assert!(result.deep_stringify_keys["svdex_listing"]["interest_rate"] == "8% annually", "authorized private offering serializes financial content") if visible
  end
  app = ActionDispatch::Integration::Session.new(Rails.application)
  app.host! "localhost"
  preview_field = DiscourseSvdex::DealVisibility::PREVIEW_FIELD
  TopicCustomField.where(name: preview_field).delete_all
  app.get "/latest.json", params: { svdex_topics: "1" }
  assert!(app.response.status == 200 && !app.response.parsed_body.fetch("topic_list").key?("svdex_has_private_offering_preview"),
    "an undisclosed private offering does not advertise its existence in Feed")
  topic.custom_fields[preview_field] = { "terms" => { "interest_rate" => "8% annually" } }
  topic.save_custom_fields
  app.get "/latest.json", params: { svdex_topics: "1" }
  public_feed = app.response.parsed_body.fetch("topic_list")
  assert!(public_feed["svdex_has_private_offering_preview"] == true &&
    public_feed.fetch("topics").none? { |entry| entry["id"] == topic.id } && !public_feed.to_json.include?(title),
    "Feed shows only an anonymous availability signal for public previews")
  invited_feed = TopicListSerializer.new(TopicQuery.new(member).list_latest, scope: member.guardian, root: false).as_json
  assert!(!invited_feed.key?(:svdex_has_private_offering_preview), "invited members do not get the restricted Feed teaser")
  app.get "/private-offerings"
  assert!(app.response.status == 200, "public private-access information page is accessible without membership")
  app.get "/private-offerings/summary.json"
  summary = app.response.parsed_body
  assert!(app.response.status == 200 && summary == {}, "public discovery never exposes private offering counts or activity")
  assert!(!SiteSetting.client_settings_hash.key?(:svdex_private_offerings_category_id) &&
    !SiteSetting.client_settings_hash.key?("svdex_private_offerings_category_id"), "global settings contain no private category ID")
  app.get "/categories.json"
  assert!(app.response.parsed_body["category_list"]["categories"].none? { |row| row["id"] == category.id }, "public information entry does not expose restricted category records")
  app.get "#{parent.url}.json", params: { svdex_company: title.split(" — ").first }
  assert!(app.response.status == 200 && JSON.parse(app.response.body)["topic_list"]["topics"].empty?, "guest combined filters never expose private-only offerings")
  app.get "/listings/companies.json", params: { q: title.split(" — ").first }
  assert!(JSON.parse(app.response.body)["companies"].empty?, "private issuer names do not leak through guest autocomplete")
  app.get "#{category.url}.json"
  assert!([403, 404].include?(app.response.status), "guest direct category URL is protected")
  app.get "/t/#{topic.id}.json"
  assert!([403, 404].include?(app.response.status), "guest direct private topic URL is protected")
  queued = NewPostManager.new(member, title: "New private offering #{SecureRandom.hex(4)}", raw: "Private offering submission for staff review and approval before publication.", category: category.id, tags: [public_tag.name, "finance"], svdex_summary: "Review required for private offerings").perform
  assert!(queued.success? && queued.action == :enqueued, "invited members' new private offerings require review")
  reviewable = queued.reviewable.reload
  begin
    reviewable.perform(Discourse.system_user, :approve_post)
    raise "Reviewer published a private offering without an exemption"
  rescue Discourse::InvalidParameters
    assert!(reviewable.reload.pending?, "private offering approval requires 506b and stays pending without it")
  end
  reviewable.payload["tags"] = [public_tag.name, "finance", "506b"]
  reviewable.save!
  approved = reviewable.perform(Discourse.system_user, :approve_post)
  assert!(approved.success? && approved.created_post.topic.tags.exists?(name: "506b"), "staff can publish an approved 506b offering")
  group.remove(member)
  assert!(!UserBadge.exists?(user: member, badge: badge), "membership removal revokes the access achievement")
  assert!(!Guardian.new(member.reload).can_see?(topic.reload), "membership removal revokes private topic access")
  # A manually awarded achievement must never grant category access.
  BadgeGranter.grant(badge, outsider)
  assert!(!Guardian.new(outsider.reload).can_see?(category), "badge ownership alone never grants private access")
  raise ActiveRecord::Rollback
end
