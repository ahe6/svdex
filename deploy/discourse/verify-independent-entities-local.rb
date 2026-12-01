# frozen_string_literal: true
abort "Local only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
Middleware::AnonymousCache.disable_anon_cache
DiscourseSvdex::Prototypes::CompanyProfiles.setup!
def entity_assert!(value, label)
  raise label unless value
  puts "PASS #{label}"
end
model = DiscourseSvdex::Prototypes::CompanyProfileRecord
model.transaction do
  staff = User.find_by!(username: "svdex")
  password = SecureRandom.hex(24)
  member = User.create!(username: "entity_#{SecureRandom.hex(4)}", email: "#{SecureRandom.hex(8)}@example.invalid", password: password, active: true, approved: true)
  member.email_tokens.update_all(confirmed: true)
  guest = ActionDispatch::Integration::Session.new(Rails.application)
  guest.host! "localhost"
  app = ActionDispatch::Integration::Session.new(Rails.application)
  app.host! "localhost"
  app.get "/session/csrf.json"
  headers = { "X-CSRF-Token" => app.response.parsed_body.fetch("csrf"), "HTTP_ACCEPT" => "application/json", "X-Requested-With" => "XMLHttpRequest" }
  app.post "/session.json", params: { login: member.username, password: password }, headers: headers
  person = model.create!(kind: "people", slug: "researcher-#{SecureRandom.hex(4)}", name: "Alex Rivera", summary: "Previously led robotics research at Harbor Instruments.", listed: true, facts: { "role" => "Partner", "location" => "United States" })
  fund = model.create!(kind: "funds", slug: "research-fund-#{SecureRandom.hex(4)}", name: "Harbor Research Fund", summary: "Early-stage research infrastructure investments.", listed: true, facts: { "aum_usd" => 25_000_000, "strategy_focus" => "VC", "vintage_year" => 2026, "fund_life" => "10-year term", "profile_key_people" => [{ "profile_id" => person.id, "role" => "Partner" }] })
  group = TagGroup.find_by_name_insensitive("People") || TagGroup.create!(name: "People")
  person_tag = Tag.create!(name: "researcher-#{SecureRandom.hex(4)}")
  group.tags << person_tag
  person.update!(facts: person.facts.merge("topic_tag_id" => person_tag.id))
  entity_assert!(DiscourseSvdex::Prototypes::CompanyProfiles.payload(person, Guardian.new)[:topics_url] == person_tag.url, "Related topics uses the person's native stable tag page")
  fund_tag = DiscourseSvdex::CompanyDirectory.tag_options("Companies", Guardian.new).first
  fund.update!(facts: fund.facts.merge("company_tag_id" => fund_tag[:id]))
  entity_assert!(DiscourseSvdex::Prototypes::CompanyProfiles.payload(fund, Guardian.new)[:topics_url] == fund_tag[:url], "fund related topics uses native company/entity tags across categories")
  guest.get "/fund-profiles/#{fund.slug}.json"
  data = guest.response.parsed_body
  entity_assert!(guest.response.status == 200 && data.dig("company", "aum_usd") == 25_000_000 && !data.key?("account"), "independent fund facts are public without a user account")
  entity_assert!(data.dig("company", "key_people", 0, "url") == person.profile_url, "fund key people link to independent person profiles")
  guest.get "/person-profiles/#{person.slug}.json"
  entity_assert!(guest.response.status == 200 && guest.response.parsed_body.dig("person", "organizations", 0, "url") == fund.profile_url, "person affiliations derive from explicit independent profile references")
  entity_assert!(!guest.response.body.include?("email") && !guest.response.parsed_body.key?("editor"), "public person profiles do not expose login or staff data")
  guest.get "/company-profiles/#{fund.slug}.json"
  entity_assert!(guest.response.status == 404, "company profile URLs cannot alias a fund")
  guest.get "/fund-profiles.json?name=Harbor&svdex_aum=10m_100m"
  entity_assert!(guest.response.status == 200 && guest.response.parsed_body.fetch("profiles").any? { |entry| entry.dig("profile", "id") == fund.id }, "independent fund search and AUM ranges use fund facts")
  guest.get "/person-profiles.json?svdex_organization=#{fund.id}&svdex_location=United%20States&svdex_role=Partner"
  entity_assert!(guest.response.status == 200 && guest.response.parsed_body.fetch("profiles").map { |entry| entry.dig("profile", "id") } == [person.id], "people filter by independent current organization, role and location")
  person_path = "/person-profiles/#{person.slug}.json"
  app.put person_path, params: { profile: { name: "Changed" } }, headers: headers
  entity_assert!(app.response.status == 403 && person.reload.name == "Alex Rivera", "ordinary members cannot rewrite curated person facts")
  reviewer = User.create!(username: "reviewer_#{SecureRandom.hex(4)}", email: "#{SecureRandom.hex(8)}@example.invalid", password: password, active: true, approved: true, admin: true)
  reviewer.email_tokens.update_all(confirmed: true)
  editor = ActionDispatch::Integration::Session.new(Rails.application)
  editor.host! "localhost"
  editor.get "/session/csrf.json"
  staff_headers = { "X-CSRF-Token" => editor.response.parsed_body.fetch("csrf"), "HTTP_ACCEPT" => "application/json", "X-Requested-With" => "XMLHttpRequest" }
  editor.post "/session.json", params: { login: reviewer.username, password: password }, headers: staff_headers
  editor.put person_path, params: { profile: { facts: { role: "Managing Partner", past_affiliations: "Harbor Instruments\nCedarline Systems" } } }, headers: staff_headers
  entity_assert!(editor.response.status == 200 && person.reload.facts["role"] == "Managing Partner", "staff edit professional facts without a fabricated user account")
  entity_assert!(editor.response.parsed_body.dig("person", "past_affiliations") == ["Harbor Instruments", "Cedarline Systems"], "staff can edit the independent past affiliation list")
  editor.put person_path, params: { profile: { facts: { net_worth: "$10M" } } }, headers: staff_headers
  entity_assert!(editor.response.status == 400 && person.reload.facts["net_worth"].nil?, "unsourced person net-worth claims cannot be saved")
  sourced = { net_worth: "$8M–$12M", net_worth_source: "https://example.org/research", net_worth_date: Date.current.iso8601, net_worth_basis: "Published estimate; uncertain and not liquid capital." }
  editor.put person_path, params: { profile: { facts: sourced } }, headers: staff_headers
  estimate = editor.response.parsed_body.dig("person", "net_worth")
  entity_assert!(editor.response.status == 200 && person.reload.facts["net_worth"] == "$1M+" &&
    estimate == { "value" => "$1M+", "sort_value" => 100_000_000, "source" => sourced[:net_worth_source], "date" => sourced[:net_worth_date] },
    "staff person estimates are saved and published as lower bands with a source and date")
  person.update!(facts: person.facts.merge("birth_year" => "1970–1975", "birth_year_source" => sourced[:net_worth_source]))
  younger = model.create!(kind: "people", slug: "person-#{SecureRandom.hex(4)}", name: "Alex Researcher",
    listed: true, facts: sourced.stringify_keys.merge("net_worth" => "$1,250,000", "birth_year" => 1985,
      "birth_year_source" => sourced[:net_worth_source]))
  unknown = model.create!(kind: "people", slug: "person-#{SecureRandom.hex(4)}", name: "Alex Unknown", listed: true)
  {
    "svdex_age" => [person.id, younger.id],
    "svdex_net_worth" => [younger.id, person.id],
  }.each do |order, descending|
    [false, true].each do |ascending|
      guest.get "/person-profiles.json", params: { name: "Alex", order: order, asc: ascending }
      ordered = guest.response.parsed_body.fetch("profiles").map { |entry| entry.dig("profile", "id") }
      ordered &= [person.id, younger.id, unknown.id]
      entity_assert!(ordered == (ascending ? descending.reverse : descending) + [unknown.id],
        "independent People keeps missing disclosures last for #{order}")
    end
  end
  editor.put "/fund-profiles/#{fund.slug}.json", params: { profile: { facts: { aum_usd: "26000000" } } }, headers: staff_headers
  entity_assert!(editor.response.status == 200 && fund.reload.facts["aum_usd"] == 26_000_000, "staff update fund AUM through the native-style profile editor endpoint")
  manager = model.create!(kind: "companies", slug: "manager-#{SecureRandom.hex(4)}", name: "Harbor Management", listed: true)
  hidden_manager = model.create!(kind: "companies", slug: "manager-#{SecureRandom.hex(4)}", name: "Unlisted Management", listed: false)
  fund_path = "/fund-profiles/#{fund.slug}.json"
  app.put fund_path, params: { profile: { manager_ids: [manager.id] } }, headers: headers, as: :json
  entity_assert!(app.response.status == 403, "ordinary members cannot edit fund managers")
  editor.put fund_path, params: { profile: { manager_ids: [person.id] } }, headers: staff_headers, as: :json
  entity_assert!(editor.response.status == 400, "manager assignments require a company profile")
  editor.put fund_path, params: { profile: { manager_ids: [manager.id, hidden_manager.id], facts: { svdex_affiliated: true } } }, headers: staff_headers, as: :json
  entity_assert!(editor.response.status == 200 && fund.reload.facts["svdex_affiliated"] == true, "staff can record managers and explicit affiliation")
  guest.get fund_path
  entity_assert!(guest.response.parsed_body.dig("company", "fund_managers").pluck("url") == [manager.profile_url], "funds link only to visible manager profiles")
  guest.get "/company-profiles/#{manager.slug}.json"
  entity_assert!(guest.response.parsed_body.dig("company", "managed_funds_url") == "#{manager.profile_url}?view=funds", "manager profiles link to their Funds view")
  guest.get "/fund-profiles.json", params: { svdex_manager: manager.id, svdex_affiliation: "svdex" }
  entity_assert!(guest.response.parsed_body.fetch("profiles").pluck("profile").pluck("id") == [fund.id], "manager and affiliation filters combine before pagination")
  guest.get "/fund-profiles.json", params: { svdex_manager: hidden_manager.id }
  entity_assert!(guest.response.parsed_body.fetch("profiles").empty?, "an unlisted manager cannot be discovered through the fund filter")
  app.put "/company-profile-interests/#{person.id}/buy.json", params: { interest: { amount: "1", currency: "USD", confirmation: "nonbinding" } }, headers: headers
  entity_assert!(app.response.status == 404, "person profiles do not accept company/fund financial interest")
  indication = DiscourseSvdex::InterestIndication.create!(company_profile_id: fund.id, user: member, side: "buy", market: "either", amount_cents: 12_345, currency: "USD", expires_at: 30.days.from_now)
  app.get "/company-profile-interests/#{fund.id}.json", headers: headers
  entity_assert!(app.response.status == 200 && app.response.parsed_body.fetch("interest").first["amount_cents"] == 12_345, "fund interest uses its own profile ID and preserves exact cents")
  [fund, person].each do |record|
    DiscourseSvdex::Prototypes::CompanyRelationships.record_discovery!(record, staff, { "provenance" => "discovered", "status" => "accepted", "contributor" => member.username, "listed_at" => record.created_at.iso8601(6), "reason" => "Reviewed public source and initial contribution" })
    history = DiscourseSvdex::Discoveries.history(member, Guardian.new(member), type: record.kind)
    entity_assert!(history[:records].any? { |entry| entry[:url] == record.profile_url && entry[:kind] == record.kind }, "#{record.kind} discovery history retains independent identity")
  end
  fund.update!(listed: false)
  guest.get "/company-profiles/#{manager.slug}.json"
  entity_assert!(guest.response.parsed_body.dig("company", "managed_funds_url").nil?, "a manager's unlisted funds do not add a public link")
  guest.get person_path
  entity_assert!(guest.response.status == 200 && guest.response.parsed_body.dig("person", "organizations").empty?, "unpublished fund affiliations do not leak on public people profiles")
  guest.get "/fund-profiles/#{fund.slug}.json"
  entity_assert!(guest.response.status == 404, "unpublished fund profiles remain private")

  %w[companies people].each do |kind|
    slug = "page-check-#{SecureRandom.hex(5)}"
    model.insert_all!((1..527).map do |number|
      { kind: kind, slug: "#{slug}-#{number}", name: format("%s %04d", slug, number), listed: number != 527 }
    end)
    path = kind == "people" ? "/person-profiles.json" : "/company-profiles.json"
    params = { name: slug, order: "username", asc: "true", svdex_screener: "1" }
    [[0, 25, 1, true], [20, 25, 501, true], [21, 1, 526, false], [22, 0, nil, false]].each do |index, size, first, more|
      guest.get path, params: params.merge(page: index)
      data = guest.response.parsed_body
      profiles = data.fetch("profiles")
      entity_assert!(guest.response.ok? && profiles.size == size && data.fetch("total") == 526 &&
        data.fetch("has_more") == more && profiles.first&.dig("profile", "slug") == (first && "#{slug}-#{first}"),
        "#{kind} page #{index} keeps stable ordering, accurate totals and unpublished records private beyond 500 entries")
    end
  end
  raise ActiveRecord::Rollback
end
puts "Independent entity checks complete; scenario records rolled back."
