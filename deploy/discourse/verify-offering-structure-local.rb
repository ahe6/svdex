# frozen_string_literal: true
abort "Local only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
Middleware::AnonymousCache.disable_anon_cache
def assert_structure!(ok, message)
  raise message unless ok
  puts "PASS #{message}"
end
parent = Category.find(SiteSetting.svdex_listings_category_id)
public_category = Category.find(SiteSetting.svdex_public_offerings_category_id)
private_category = Category.find(SiteSetting.svdex_private_offerings_category_id)
assert_structure!(parent.name == "Securities" && public_category.name == "Public listings" && private_category.name == "Private offerings", "securities categories use approved names")
assert_structure!([public_category, private_category].all? { |c| c.parent_category_id == parent.id }, "both offering categories are children of the combined parent")
assert_structure!(!public_category.read_restricted? && private_category.read_restricted?, "visibility remains enforced by native category permissions")
assert_structure!(!Topic.where(category_id: parent.id).where.not(id: parent.topic_id).exists?, "existing public offerings moved out of the parent without duplicates")
assert_structure!(SiteSetting.default_subcategory_on_read_only_category, "native New Topic falls back to a writable child")
actor = User.find_by!(username: "svdex")
User.transaction do
  member = User.create!(username: "structure_#{SecureRandom.hex(3)}", email: "#{SecureRandom.hex(10)}@example.invalid", password: SecureRandom.hex(24), active: true, approved: true, trust_level: 2)
  assert_structure!(!member.guardian.can_create_topic_on_category?(parent) && member.guardian.can_create_topic_on_category?(public_category), "ordinary members post in the public child, not its container")
  public_topic, private_topic = [public_category, private_category].map do |category|
    tags = category == public_category ? %w[svdex finance 506c] : %w[svdex finance 506b]
    PostCreator.create!(actor, title: "Structured offering #{SecureRandom.hex(5)}", raw: "Offering structure and access verification content.", category: category.id, tags: tags, skip_validations: true, skip_jobs: true).topic
  end
  assert_structure!(public_topic.tags.pluck(:name).include?("public-offering") && private_topic.tags.pluck(:name).include?("private-offering"), "visibility tags are added automatically to new offering topics")
  assert_structure!(public_topic.tags.exists?(name: "506c") && private_topic.tags.exists?(name: "506b"),
    "public and private offerings carry their corresponding reviewed exemption")
  [%w[svdex finance], %w[svdex finance 506c]].each do |tags|
    begin
      PostCreator.create!(actor, title: "Unclassified offering #{SecureRandom.hex(5)}", raw: "An offering with an invalid exemption.",
        category: private_category.id, tags: tags, skip_validations: true, skip_jobs: true)
      raise "Published private offering without 506b"
    rescue Discourse::InvalidParameters
      puts "PASS private offering cannot publish without 506b"
    end
  end
  assert_structure!(DiscourseTagging.tag_topic_by_names(private_topic, actor.guardian, %w[svdex finance private-offering 506b]), "staff can record one reviewed exemption tag")
  assert_structure!(!DiscourseTagging.tag_topic_by_names(private_topic, member.guardian, %w[svdex finance private-offering 506c]), "native tag-group permissions prevent unreviewed member exemption claims")
  assert_structure!(DiscourseTagging.tag_topic_by_names(public_topic, actor.guardian, %w[svdex finance 506c]), "staff topic editing remains available")
  assert_structure!(public_topic.tags.reload.pluck(:name).include?("public-offering"), "visibility label cannot become stale when tags are edited")
  [nil, member, actor].each do |viewer|
    ids = TopicQuery.new(viewer, category: parent.id, per_page: 100).list_latest.topics.map(&:id)
    assert_structure!(ids.include?(public_topic.id) && ids.include?(private_topic.id) == (viewer == actor), "combined parent respects #{viewer == actor ? 'staff' : viewer ? 'member' : 'guest'} topic access")
    home_ids = TopicQuery.new(viewer, per_page: 100).list_latest.topics.map(&:id)
    assert_structure!(home_ids.include?(public_topic.id) && home_ids.include?(private_topic.id) == (viewer == actor), "Home recognizes both children without bypassing native security")
  end
  private_topic.update!(visible: false)
  assert_structure!(DiscourseTagging.tag_topic_by_names(private_topic, actor.guardian, %w[svdex finance 506c]), "staff can classify an unlisted offering before publishing it")
  private_topic.change_category_to_id(public_category.id, silent: true)
  assert_structure!((private_topic.tags.reload.pluck(:name) & %w[public-offering private-offering]) == ["public-offering"], "an authorized category move replaces the visibility label")
  private_topic.change_category_to_id(private_category.id, silent: true)
  assert_structure!((private_topic.tags.reload.pluck(:name) & %w[public-offering private-offering]) == ["private-offering"], "moving back to the restricted category restores the private label")
  assert_structure!(!private_topic.update(visible: true), "a private offering with a public exemption cannot be relisted")
  private_topic.reload
  public_topic.change_category_to_id(Category.find_by!(slug: "discussion").id, silent: true)
  assert_structure!(!public_topic.tags.reload.where(name: %w[public-offering private-offering]).exists?, "moving out of Offerings removes the derived visibility label")

  market = DiscourseSvdex::MarketTopicsController
  ask = PostCreator.create!(actor, title: "Class A sell interest #{SecureRandom.hex(5)}", raw: "Offering structure and access verification content.",
    category: market.public_category.id, tags: %w[sell-interest], skip_validations: true, skip_jobs: true).topic
  revised = PostRevisor.new(ask.first_post).revise!(actor, { tags: %w[sell-interest 4a7] }, skip_validations: true, bypass_bump: true)
  assert_structure!(revised && ask.reload.category_id == DiscourseSvdex::DealVisibility.private_asks.id, "classifying a public ask moves it into the secured native category")
  assert_structure!(!member.guardian.can_see?(ask) && actor.guardian.can_see?(ask), "only approved viewers can read the restricted ask")
  direct_ask = PostCreator.create!(actor, title: "Restricted interest #{SecureRandom.hex(5)}", raw: "Offering structure and access verification content.",
    category: DiscourseSvdex::DealVisibility.private_asks.id, tags: %w[sell-interest 4a7], skip_validations: true, skip_jobs: true).topic
  assert_structure!(!direct_ask.update(category_id: market.public_category.id), "an ask created directly in the secured category cannot move into public interest")

  private_topic.update!(title: "Private source identifier")
  private_topic.custom_fields["svdex_valuation_cap"] = "USD 24,000,000"
  private_topic.custom_fields["svdex_minimum"] = "USD 25,000 for company members"
  private_topic.custom_fields["svdex_terms"] = "Contact the team for current terms"
  preview = DiscourseSvdex::DealVisibility.preview_terms(private_topic)
  assert_structure!(preview == { "valuation_cap" => "USD 24,000,000" }, "anonymous previews retain numeric terms and omit authored identifiers")
  raise ActiveRecord::Rollback
end
puts "Offering structure checks complete; all test records rolled back."
