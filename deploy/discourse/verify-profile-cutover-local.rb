# frozen_string_literal: true

abort "Local only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
require Rails.root.join("plugins/discourse-svdex/lib/discourse_svdex/profile_cutover").to_s

connection = ActiveRecord::Base.connection
previous_path = connection.schema_search_path
schema = "svdex_cutover_#{SecureRandom.hex(8)}"
begin
  connection.transaction(requires_new: true) do
    connection.execute("CREATE SCHEMA #{schema}")
    connection.schema_search_path = schema
    migrations = Rails.root.join("plugins/discourse-svdex/db/migrate")
    %w[
      20261113000000_create_svdex_interest_indications
      20261114000000_add_aggregate_consent_to_svdex_interest_indications
      20261114010000_create_svdex_offering_bids
      20261116000000_create_svdex_discoveries
      20261124030000_scope_svdex_interest_to_listings
      20261127000000_prepare_svdex_independent_profiles
    ].each { |file| require migrations.join(file).to_s }
    %i[users uploads topics].each { |table| connection.create_table(table) }
    [CreateSvdexInterestIndications, AddAggregateConsentToSvdexInterestIndications,
     CreateSvdexOfferingBids, CreateSvdexDiscoveries].each do |migration|
      migration.new.change
    end
    ScopeSvdexInterestToListings.new.up
    connection.execute("INSERT INTO users (id) VALUES (1), (2)")
    connection.execute("INSERT INTO topics (id) VALUES (1)")
    connection.execute(<<~SQL)
      INSERT INTO svdex_interest_indications
        (user_id, organization_id, side, market, amount_cents, expires_at, aggregate_consent_at, created_at, updated_at)
      VALUES (1, 2, 'buy', 'either', 25001, CURRENT_TIMESTAMP + INTERVAL '1 month', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
    SQL
    connection.execute(<<~SQL)
      INSERT INTO svdex_offering_bids
        (user_id, organization_id, topic_id, amount_cents, proposed_terms, confirmed_at, expires_at, created_at, updated_at)
      VALUES (1, 2, 1, 18002, 'Previous release terms', CURRENT_TIMESTAMP,
        CURRENT_TIMESTAMP + INTERVAL '1 month', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
    SQL
    connection.execute(<<~SQL)
      INSERT INTO svdex_discoveries
        (entity_user_id, original_entity_user_id, entity_kind, listed_at, created_at, updated_at)
      VALUES (2, 2, 'companies', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
    SQL
    tables = %w[svdex_interest_indications svdex_offering_bids svdex_discoveries]
    before = tables.to_h { |table| [table, connection.select_all("SELECT * FROM #{table} ORDER BY id").to_a] }
    PrepareSvdexIndependentProfiles.new.up
    before.each do |table, rows|
      fields = rows.first.keys.map { |key| connection.quote_column_name(key) }.join(", ")
      raise "Previous release rows changed in #{table}" unless
        rows == connection.select_all("SELECT #{fields} FROM #{table} ORDER BY id").to_a
    end
    raise "Independent table was not installed" unless connection.table_exists?(:svdex_company_profile_records)
    puts "PASS previous account-backed schema upgraded without changing bids, indications or discoveries"
    raise ActiveRecord::Rollback
  end
ensure
  connection.schema_search_path = previous_path
end

cutover = DiscourseSvdex::ProfileCutover
profile = DiscourseSvdex::Prototypes::CompanyProfileRecord
profile.transaction do
  suffix = SecureRandom.hex(5)
  issuer = User.create!(username: "legacy_#{suffix}", email: "legacy_#{suffix}@example.invalid", active: true)
  member = User.create!(username: "bidder_#{suffix}", email: "bidder_#{suffix}@example.invalid", active: true)
  listing = Category.find(SiteSetting.svdex_public_offerings_category_id).topics
    .where.not(id: Category.select(:topic_id)).first!
  indication = DiscourseSvdex::InterestIndication.create!(organization: issuer, user: member, side: "buy",
    market: "either", amount_cents: 25_001, aggregate_consent_at: Time.current, expires_at: 30.days.from_now)
  bid = DiscourseSvdex::OfferingBid.create!(organization: issuer, user: member, topic: listing,
    amount_cents: 18_002, proposed_terms: "Local upgrade fixture", confirmed_at: Time.current, expires_at: 30.days.from_now)
  discovery = DiscourseSvdex::Discovery.create!(entity_user_id: issuer.id, original_entity_user_id: issuer.id,
    entity_kind: "companies", provenance: "staff_added", status: "accepted")
  staff = Discourse.system_user
  review = DiscourseSvdex::InterestVerification.create!(user: member, side: "sell", target_type: "account", target_id: issuer.id,
    amount_cents: 40_000, currency: "USD", checked_on: Date.current, expires_on: 30.days.from_now.to_date,
    evidence_reference: "Local cutover fixture", holding_details: "Test shares",
    reviewer: staff, original_reviewer_id: staff.id)
  legacy_rows = [indication, bid, discovery, review]
  preserved = legacy_rows.map(&:attributes)
  slug = "cutover-#{suffix}"
  profile.create!(kind: "people", slug: slug, name: "Same-slug person")
  record = profile.create!(kind: "companies", slug: slug, name: "Existing company", official_account: issuer)
  independent = DiscourseSvdex::InterestIndication.create!(company_profile: record, user: member, side: "buy",
    market: "either", amount_cents: 30_000, expires_at: 30.days.from_now)
  independent_discovery = DiscourseSvdex::Discovery.create!(company_profile: record, original_company_profile_id: record.id,
    entity_kind: "companies", provenance: "staff_added", status: "accepted")
  mapping = { "kind" => "companies", "slug" => slug, "name" => "Reviewed company", "legacy_user_id" => issuer.id }
  before = cutover.stage!([])
  preview = cutover.stage!([mapping])
  %i[unmapped_interest_rows unmapped_offering_bid_rows unmapped_discovery_rows unmapped_capacity_review_rows].each do |key|
    raise "Preview missed #{key}" unless preview.fetch(key) == before.fetch(key) - 1
  end
  %i[overlapping_interest_rows overlapping_discovery_rows unpublished_linked_profiles].each do |key|
    raise "Preview missed #{key}" unless preview.fetch(key) == before.fetch(key) + 1
  end
  raise "Preview committed" if record.reload.legacy_user_id
  raise "Apply differs from preview" unless cutover.stage!([mapping], apply: true) == preview
  raise "Reapplying changed the report" unless cutover.stage!([mapping], apply: true) == preview
  record.reload
  raise "Existing profile changed" unless record.legacy_user_id == issuer.id && record.name == "Existing company"
  record.update!(official_account: nil)
  raise "Unlinking lost issuer identity" unless record.reload.legacy_user_id == issuer.id
  begin
    cutover.stage!([mapping.merge("slug" => "#{slug}-duplicate")], apply: true)
    raise "Conflicting association was accepted"
  rescue cutover::Invalid
    # Preserve the original reviewed association.
  end
  raise "Legacy records changed" unless legacy_rows.map { |row| row.reload.attributes } == preserved
  raise "Independent records were changed" unless independent.reload.amount_cents == 30_000 && independent_discovery.reload.status == "accepted"
  begin
    cutover.rehearse!([mapping])
    raise "Rehearsal accepted overlapping records"
  rescue cutover::Invalid => error
    raise unless error.message.include?("overlapping")
  end
  independent.delete
  independent_discovery.delete
  expected = {
    moved_interest_rows: 1, moved_discovery_rows: 1,
    legacy_offering_bid_rows: 1, legacy_capacity_review_rows: 1,
  }
  2.times do
    raise "Rehearsal missed mapped rows" unless cutover.rehearse!([mapping]) == expected
    raise "Rehearsal wrote back legacy fields" unless legacy_rows.map { |row| row.reload.attributes } == preserved
    raise "Rehearsal left independent records" if DiscourseSvdex::InterestIndication.exists?(company_profile_id: record.id) ||
      DiscourseSvdex::Discovery.exists?(company_profile_id: record.id)
  end
  puts "PASS reviewed identity can be previewed, reapplied and unlinked with legacy records untouched"
  puts "PASS reference rehearsal rejects collisions, exercises both reference moves, and always rolls back"
  raise ActiveRecord::Rollback
end
