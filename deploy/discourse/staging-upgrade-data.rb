# frozen_string_literal: true
# This fixture and its fingerprints are for the isolated staging site only.
require "base64"
require "tempfile"
require Rails.root.join("plugins/discourse-svdex/app/models/discourse_svdex/offering_bid").to_s

module SvdexStagingUpgradeData
  USERNAME = "svdex-upgrade-check"
  TITLE = "SVDEX — Series A Preferred Extension"
  FILE = "preferred-equity-overview.png"
  PIXEL_DATA = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR4nGPQTiyiKWIYtWDUglELRi0YtWDUglELRi0YtWDUglELhooFANkB+C69HUwjAAAAAElFTkSuQmCC".freeze
  SETTINGS = %i[general_category_id contact_url backup_frequency backup_with_uploads
    svdex_interest_enabled svdex_interest_public_totals
    svdex_events_category_id svdex_private_offerings_category_id svdex_private_access_form_url].freeze

  def self.validate_environment!
    raise "Isolated staging required" unless GlobalSetting.hostname == "staging.svdex.com" &&
      SiteSetting.login_required && !SiteSetting.allow_new_registrations &&
      SiteSetting.disable_emails == "yes" && SiteSetting.svdex_private_access_form_url.blank?
  end

  def self.seed!
    validate_environment!
    company = fixture_user!("svdex-company")
    unless User.exists?(username: USERNAME)
      User.create!(username: USERNAME, email: "#{USERNAME}@example.invalid", password: SecureRandom.hex(32),
        active: true, approved: true, trust_level: 2)
    end
    member = fixture_user!(USERNAME)
    member.email_tokens.where(confirmed: false).update_all(confirmed: true)
    group = Group.find_by!(name: SiteSetting.svdex_private_offerings_group_name)
    group.add(member) unless group.users.exists?(id: member.id)
    category = Category.find(SiteSetting.svdex_private_offerings_category_id)
    topic = category.topics.find_by(title: TITLE, user_id: company.id)
    unless topic
      owner = User.find_by!(username: "svdex", admin: true)
      upload = Tempfile.create(["svdex-upgrade-", ".png"], binmode: true) do |file|
        file.write(Base64.strict_decode64(PIXEL_DATA))
        file.flush
        UploadCreator.new(file, FILE).create_for(owner.id)
      end
      raise "Could not create the staging attachment: #{upload.errors.full_messages.join(", ")}" unless upload.persisted?
      topic = PostCreator.create!(company, title: TITLE, category: category.id,
        raw: "Follow-on preferred equity for company research and data infrastructure. See the attachment for the round overview.\n\n[Attachment](#{upload.short_url})",
        tags: %w[506b], guardian: owner.guardian, skip_validations: true, skip_jobs: true).topic
      topic.tags << Tag.where(name: %w[svdex finance]).to_a
      UploadReference.ensure_exist!(upload_ids: [upload.id], target: topic.first_post)
    end

    DiscourseSvdex::InterestIndication.find_or_create_by!(user: member, organization: company, side: "buy") do |row|
      row.assign_attributes(market: "either", amount_cents: 125_001,
        aggregate_consent_at: Time.current, expires_at: 1.year.from_now)
    end
    DiscourseSvdex::OfferingBid.find_or_create_by!(user: member, topic: topic) do |row|
      row.assign_attributes(organization: company, amount_cents: 230_001,
        proposed_terms: "Subject to a review of the preferred share terms.", confirmed_at: Time.current, expires_at: 1.year.from_now)
    end
    fingerprint!
    puts "Isolated staging preservation fixture ready."
  end

  def self.fixture_user!(username)
    user = User.find_by!(username: username)
    raise "Unexpected staging fixture account" unless user.email == "#{username}@example.invalid"
    user
  end
  private_class_method :fixture_user!

  def self.fingerprint!
    validate_environment!
    member = fixture_user!(USERNAME)
    company = fixture_user!("svdex-company")
    category = Category.find(SiteSetting.svdex_private_offerings_category_id)
    topic = category.topics.find_by!(title: TITLE, user_id: company.id)
    upload = topic.first_post.uploads.find_by!(original_filename: FILE)
    path = Discourse.store.path_for(upload) || Discourse.store.download!(upload)
    raise "Staging attachment is missing" unless path && File.file?(path)
    file_digest = Digest::SHA256.file(path).hexdigest
    raise "Staging permission check failed" unless category.read_restricted? &&
      member.guardian.can_see?(topic) && !Guardian.new.can_see?(topic)
    indication = DiscourseSvdex::InterestIndication.where(user: member, side: "buy").sole
    bid = DiscourseSvdex::OfferingBid.find_by!(user: member, topic: topic)
    discovery = DiscourseSvdex::Discovery.find_by!(entity_user_id: company.id, superseded_by_id: nil)
    fields = {
      people: [member.id, company.id],
      topic: [category.id, topic.id, topic.first_post.id, topic.first_post.raw, topic.tags.order(:id).pluck(:id)],
      attachment: [upload.id, upload.sha1, upload.filesize, file_digest],
      permissions: [category.category_groups.order(:group_id).pluck(:group_id, :permission_type), member.groups.order(:id).pluck(:id)],
      discovery: discovery.attributes.slice(*%w[id entity_user_id original_entity_user_id contributor_user_id
        original_contributor_user_id entity_kind provenance status listed_at]),
      indication: indication.attributes.slice(*%w[id user_id organization_id side market currency amount_cents
        aggregate_consent_at source_was_restricted expires_at withdrawn_at]),
      bid: bid.attributes.slice(*%w[id user_id organization_id topic_id amount_cents currency proposed_terms
        confirmed_at expires_at withdrawn_at]),
      settings: SETTINGS.to_h { |key| [key, SiteSetting.public_send(key)] }
    }
    Digest::SHA256.hexdigest(JSON.generate(fields))
  end
end

if ENV["SVDEX_STAGING_UPGRADE_DATA"] == "seed"
  SvdexStagingUpgradeData.seed!
elsif ENV["SVDEX_STAGING_UPGRADE_DATA"] == "snapshot"
  puts "SVDEX_STAGE_SNAPSHOT #{SvdexStagingUpgradeData.fingerprint!}"
end
