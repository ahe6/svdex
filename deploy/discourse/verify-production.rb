# frozen_string_literal: true

module SvdexProductionSmoke
  def self.run!(hostname:, owner:)
    assert!(owner&.admin? && owner.active?, "the site owner is an active administrator")
    assert!(SiteSetting.backup_with_uploads && SiteSetting.backup_frequency.positive?, "automatic native backups include uploads")

    guardian = Guardian.new
    offerings = Category.find(SiteSetting.svdex_listings_category_id)
    public_offerings = Category.find(SiteSetting.svdex_public_offerings_category_id)
    private_offerings = Category.find(SiteSetting.svdex_private_offerings_category_id)
    staff = Category.find_by!(slug: "staff", parent_category_id: nil)
    group = Group.find_by!(name: SiteSetting.svdex_private_offerings_group_name)

    assert!(guardian.can_see?(offerings) && guardian.can_see?(public_offerings) && public_offerings.parent_category_id == offerings.id,
      "public offerings remain reachable under Offerings")
    assert!(private_offerings.parent_category_id == offerings.id && private_offerings.read_restricted?,
      "private offerings use a native restricted subcategory")
    assert!(!group.public_admission && !group.allow_membership_requests, "private access remains invitation-only")
    assert!(private_offerings.groups.exists?(id: group.id) &&
      !private_offerings.groups.exists?(id: Group::AUTO_GROUPS.fetch(:everyone)),
      "private offerings grant access to the invitation group and deny the everyone group")

    app = ActionDispatch::Integration::Session.new(Rails.application)
    app.host!(hostname)
    app.https! if hostname == "svdex.com"
    app.get "/site.json"
    assert!(app.response.status == 200, "native site metadata is available")
    site = app.response.parsed_body
    ids = site.fetch("categories").map { |category| category.fetch("id") }
    assert!(ids.include?(public_offerings.id), "public offerings appear in native browsing")
    assert!(!site.key?("svdex_private_offerings_category_id"), "public site metadata excludes the private category setting")

    [staff, private_offerings].each do |category|
      assert!(category.read_restricted? && !guardian.can_see?(category) && !ids.include?(category.id),
        "native public browsing excludes #{category.name}")
      app.get "#{category.url}.json"
      assert!([403, 404].include?(app.response.status), "direct guest category request is denied")
    end

    private_topic = private_offerings.topics.where.not(id: private_offerings.topic_id).order(:id).first
    if private_topic
      app.get "/t/#{private_topic.id}.json"
      assert!([403, 404].include?(app.response.status), "direct guest private offering request is denied")
    end

    app.get "/my-listings"
    assert!([302, 403, 404].include?(app.response.status), "My Listings requires a signed-in user")
    app.get "/private-offerings/summary.json"
    assert!(app.response.status == 200 && app.response.parsed_body == {}, "public onboarding exposes no private listing data")
    puts "Production smoke checks complete. No fixtures created."
  end

  def self.assert!(condition, message)
    raise message unless condition
    puts "PASS #{message}"
  end
  private_class_method :assert!
end

if ENV["SVDEX_PRODUCTION_CHECK"] == "1"
  abort "Explicit production check requires public svdex.com" unless GlobalSetting.hostname == "svdex.com" && !SiteSetting.login_required
  owner_email = ENV.fetch("DISCOURSE_DEVELOPER_EMAILS").split(",").first.strip
  SvdexProductionSmoke.run!(hostname: GlobalSetting.hostname, owner: User.find_by_email(owner_email))
end
