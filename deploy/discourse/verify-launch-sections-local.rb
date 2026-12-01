# frozen_string_literal: true

abort "Local only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
Middleware::AnonymousCache.disable_anon_cache

def launch_assert!(value, message)
  raise message unless value
  puts "PASS #{message}"
end

def launch_session(user = nil, password = nil)
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.host! "localhost"
  session.remote_addr = "198.18.#{SecureRandom.random_number(256)}.#{SecureRandom.random_number(254) + 1}"
  headers = { "X-Requested-With" => "XMLHttpRequest", "HTTP_ACCEPT" => "application/json" }
  return [session, headers] unless user
  session.get "/session/csrf.json", headers: headers
  headers["X-CSRF-Token"] = session.response.parsed_body.fetch("csrf")
  session.post "/session.json", params: { login: user.username, password: password }, headers: headers
  raise "Login failed" unless session.response.status == 200
  [session, headers]
end

def launch_user!(password, admin: false)
  suffix = SecureRandom.hex(5)
  user = User.create!(username: "launch_#{suffix}", email: "#{suffix}@example.invalid",
    password: password, active: true, approved: true, admin: admin, trust_level: 2)
  user.email_tokens.update_all(confirmed: true)
  user
end

def launch_rows(session, query = {})
  session.get "/securities-activity.json", params: query
  raise "Securities request failed: #{session.response.status}" unless session.response.status == 200
  session.response.parsed_body.fetch("rows")
end

def launch_interest!(user, profile:, side: "buy", consent: true, **attrs)
  DiscourseSvdex::InterestIndication.create!({ user: user, company_profile: profile, side: side, market: "secondary",
    currency: "USD", amount_cents: 10_000, expires_at: 30.days.from_now,
    aggregate_consent_at: consent ? Time.current : nil, **attrs })
end

def launch_review!(actor, row)
  DiscourseSvdex::InterestVerification.record!(row.user, actor: actor, side: row.side, amount: "5000.00",
    checked_on: Date.current.iso8601, expires_on: (Date.current + 30).iso8601,
    evidence_reference: "Local rolled-back check", **(row.side == "sell" ? { target_type: "company",
      target_id: row.company_profile_id, holding_details: "Fixture holding only" } : {}))
end

homepage = DiscoursePluginRegistry.homepage_options.find { |option| option[:id] == HomepageHelper.resolve }
launch_assert!(homepage&.values_at(:name, :path) == ["Companies", "/companies"], "the native homepage points to Companies")
launch_assert!(DiscourseSvdex::InterestIndication.public_totals?, "public-total eligibility enabled on local fixture site")

User.transaction do
  password = SecureRandom.hex(24)
  staff = launch_user!(password, admin: true)
  one = launch_user!(password)
  two = launch_user!(password)
  three = launch_user!(password)
  guest, = launch_session
  admin, staff_headers = launch_session(staff, password)
  member, member_headers = launch_session(one, password)
  other, other_headers = launch_session(two, password)

  namespace = SecureRandom.hex(5)
  build = ->(label, listed = true) {
    DiscourseSvdex::Prototypes::CompanyProfileRecord.create!(name: "#{label} #{namespace}", slug: "#{label.downcase}-#{namespace}",
      summary: "A temporary company for launch behavior tests.", kind: "companies", listed: listed)
  }
  company = build.call("Visible")
  company.update!(facts: { "last_valuation_usd" => 25_000_000 })
  private_company = build.call("Private", false)
  expired = build.call("Expired")
  restricted = build.call("Restricted")
  primary = build.call("Primary")
  unconsented = build.call("Unconsented")
  debt_company = build.call("Debt")
  buy = launch_interest!(one, profile: company, instrument_type: "equity", security_class: "Private buy class",
    detail_consent_at: Time.current)
  sell = launch_interest!(two, profile: company, side: "sell", instrument_type: "equity",
    security_class: "Class A preferred", round_reference: "Round 2 private identifier", detail_consent_at: Time.current, amount_cents: 20_000)
  debt = launch_interest!(two, profile: debt_company, side: "sell", instrument_type: "debt",
    security_class: "Senior notes due 2032", detail_consent_at: Time.current, amount_cents: 30_000)
  rows = [buy, sell, debt,
    launch_interest!(one, profile: private_company),
    launch_interest!(one, profile: expired, expires_at: 1.minute.ago),
    launch_interest!(one, profile: restricted, source_was_restricted: true),
    launch_interest!(one, profile: primary, market: "primary"),
    launch_interest!(one, profile: unconsented, consent: false)]
  rows.uniq { |row| [row.user_id, row.side, row.side == "sell" && row.company_profile_id] }.each { |row| launch_review!(staff, row) }
  launch_interest!(three, profile: company, amount_cents: 99_999)

  board = launch_rows(guest, q: namespace, sort: "buying")
  launch_assert!(board.size == 2 && board.any? { |entry| entry["name"] == primary.name && entry["buy_cents"] == "10000" } &&
    board.find { |entry| entry["name"] == company.name }&.values_at("buy_cents", "sell_cents") == %w[10000 20000],
    "All includes both primary and secondary indications while excluding private, expired, unconsented and uncovered records")
  board_key = board.find { |entry| entry["name"] == company.name }.fetch("id")
  initial_company = board.find { |entry| entry["id"] == board_key }
  launch_assert!(initial_company["last_valuation_usd"].to_i == 25_000_000 &&
    !guest.response.body.include?("Private buy class"), "All uses the company valuation and excludes private class terms")
  launch_assert!(initial_company["instrument_types"].empty?, "unreviewed instruments stay out of the All table")
  market_timestamp = buy.reload.market_activity_at
  buy.update!(round_reference: "Private draft")
  launch_assert!(buy.reload.market_activity_at == market_timestamp, "Editing private terms does not bump market activity")
  guest.get "/company-profiles.json", params: { kind: "all", name: namespace, svdex_screener: "1", order: "svdex_market" }
  screener = guest.response.parsed_body.fetch("profiles").index_by { |entry| entry.dig("profile", "id") }
  launch_assert!(screener.keys.first == company.id && !screener.key?(private_company.id) &&
    screener.dig(company.id, "company", "interest_totals") == { "buy" => 10_000, "sell" => 20_000 } &&
    [expired, restricted, unconsented, debt_company].all? { |record|
      screener.dig(record.id, "company", "interest_totals") == {} &&
        screener.dig(record.id, "company", "market_activity_at").nil?
    }, "The Companies screener includes inactive companies without leaking ineligible interest or activity")

  market_path = "/listings/market-topics/#{board_key}"
  market_fields = { title: "Required market fields #{namespace}",
    description: "An interest post with a price range and a minimum transaction size." }
  member.post "#{market_path}.json", params: market_fields.merge(side: "buy"), headers: member_headers
  launch_assert!(member.response.status == 400, "publishing a bid requires an amount")
  member.post "#{market_path}.json", params: market_fields.merge(side: "sell", exemption: "rule-144"), headers: member_headers
  launch_assert!(member.response.status == 400, "publishing an ask requires an amount")
  member.post "#{market_path}.json", params: market_fields.merge(side: "sell", amount: "900"), headers: member_headers
  launch_assert!(member.response.status == 400, "publishing an ask requires a supported exemption")
  member.post "#{market_path}.json", params: market_fields.merge(side: "sell", amount: "900", exemption: "506c"), headers: member_headers
  launch_assert!(member.response.status == 400, "an offering exemption is not accepted as an ask exemption")
  private_fields = market_fields.merge(side: "sell", exemption: "4a7", amount: "900")
  member.post "#{market_path}.json", params: private_fields, headers: member_headers
  launch_assert!(member.response.status == 403, "an unapproved member cannot publish an ask in the restricted category")

  other.post "#{market_path}.json", params: market_fields.merge(side: "sell", exemption: "rule-144", amount: "450"), headers: other_headers
  launch_assert!(other.response.status == 200, "an ordinary member can post a public Rule 144 ask with no security class (#{other.response.body unless other.response.status == 200})")
  public_ask = Topic.find(other.response.parsed_body.fetch("id"))
  guest.get "#{market_path}.json"
  launch_assert!(guest.response.parsed_body.dig("boards", "sell").any? { |row| row.values_at("id", "exemption", "amount_cents") == [public_ask.id, "Rule 144", 45_000] },
    "a public ask shows its selected exemption and USD amount")
  other.delete "#{market_path}/#{public_ask.id}.json", headers: other_headers
  launch_assert!(other.response.status == 200, "a member can close their public ask")
  member.post "#{market_path}.json", params: { side: "buy", title: "New public bid #{namespace}",
    description: "A public indication of interest with a range that can be discussed privately.",
    amount: "250–500" }, headers: member_headers
  launch_assert!(member.response.status == 200, "a member can publish market interest from the company board")
  public_bid = Topic.find(member.response.parsed_body.fetch("id"))
  guest.get "#{market_path}.json"
  market = guest.response.parsed_body
  launch_assert!(market.dig("published", "buy_cents") == "25000" && market.dig("published", "buy_minimum") &&
    market.dig("published", "sell_cents") == "20000", "the public bid contributes its lower bound and replaces the same member's legacy buy amount")
  guest.get "/company-profiles.json", params: { kind: "all", name: company.name, svdex_screener: "1" }
  public_totals = guest.response.parsed_body.fetch("profiles").first.fetch("company")
  launch_assert!(public_totals["interest_totals"] == { "buy" => 25_000, "sell" => 20_000 } &&
    public_totals["interest_minimums"] == { "buy" => true }, "Companies uses the same totals as the public market board")
  approved_seller = launch_user!(password)
  Group.find_by!(name: SiteSetting.svdex_private_offerings_group_name).add(approved_seller)
  seller, seller_headers = launch_session(approved_seller, password)
  seller.post "#{market_path}.json", params: private_fields.merge(title: "Restricted ask #{namespace}"), headers: seller_headers
  launch_assert!(seller.response.status == 200, "an approved seller can post a Section 4(a)(7) ask (#{seller.response.body unless seller.response.status == 200})")
  private_ask = Topic.find(seller.response.parsed_body.fetch("id"))
  market_topics = DiscourseSvdex::MarketTopicsController
  launch_assert!(private_ask.category_id == DiscourseSvdex::DealVisibility.private_asks.id &&
    private_ask.custom_fields[market_topics::AUDIENCE_FIELD] == private_ask.category_id.to_s,
    "Section 4(a)(7) starts in its restricted category and cannot be moved out")
  guest.get "#{private_ask.relative_url}.json"
  launch_assert!([403, 404].include?(guest.response.status), "a restricted ask is inaccessible by direct guest link")
  owned_asks_path = "/topics/created-by/#{approved_seller.username}.json"
  owned_asks_params = { category: market_topics.public_category.id, tags: ["sell-interest"], match_all_tags: true }
  seller.get owned_asks_path, params: owned_asks_params, headers: seller_headers
  launch_assert!(seller.response.parsed_body.dig("topic_list", "topics").any? { |topic| topic["id"] == private_ask.id },
    "the approved seller can find their restricted ask through My Listings")
  guest.get owned_asks_path, params: owned_asks_params
  launch_assert!(guest.response.parsed_body.dig("topic_list", "topics").none? { |topic| topic["id"] == private_ask.id },
    "a guest cannot find a restricted ask through its author's topic list")
  [guest, member].each do |viewer|
    viewer.get "#{market_path}.json"
    market = viewer.response.parsed_body
    launch_assert!(market["asks_public_only"] && market.dig("published", "sell_cents") == "20000" &&
      market.dig("boards", "sell").one? { |row| row["restricted"] && row.keys.sort == %w[id restricted] },
      "the masked ask omits its exemption and amount and cannot affect the public total")
  end
  admin.get "#{market_path}.json", headers: staff_headers
  market = admin.response.parsed_body
  launch_assert!(!market["asks_public_only"] && market.dig("published", "sell_cents") == "110000" &&
    market.dig("boards", "sell").any? { |row| row.values_at("id", "exemption", "amount_cents") == [private_ask.id, "4(a)(7)", 90_000] },
    "approved viewers can see the private ask, exemption, amount and combined total")
  seller.delete "#{market_path}/#{private_ask.id}.json", headers: seller_headers
  launch_assert!(seller.response.status == 200, "an approved seller can close their restricted ask")
  public_bid.first_post.update_columns(hidden: true)
  guest.get "#{market_path}.json"
  launch_assert!(guest.response.parsed_body.dig("published", "buy_cents") == "10000",
    "hidden public topics do not contribute to outstanding interest")
  public_bid.first_post.update_columns(hidden: false)
  member.delete "#{market_path}/#{public_bid.id}.json", headers: member_headers
  launch_assert!(member.response.status == 200, "owners can close a public bid")
  guest.get "#{market_path}.json"
  launch_assert!(guest.response.parsed_body.dig("published", "buy_cents") == "10000",
    "closed public topics do not contribute to outstanding interest")

  badge_member = launch_user!(password)
  badge_session, badge_headers = launch_session(badge_member, password)
  reviewed = DiscourseSvdex::InterestVerification.record!(badge_member, actor: staff, side: "buy", amount: "579321.01",
    checked_on: Date.current.iso8601, expires_on: (Date.current + 30).iso8601,
    evidence_reference: "Private proof for badge check")
  badge_session.get "#{market_path}.json", headers: badge_headers
  launch_assert!(badge_session.response.parsed_body["shareable_verification_tiers"] == { "buy" => 500_000 },
    "the posting member sees a rounded buying tier without receiving the exact review or evidence from the board")
  guest.get "#{market_path}.json"
  launch_assert!(guest.response.parsed_body["shareable_verification_tiers"].empty?, "guests cannot look up a member's shareable verification tiers")
  bid_fields = { side: "buy", title: "Published capacity badge #{namespace}", amount: "750",
    description: "This public bid can disclose my verified capacity tier on the market board." }
  badge_session.post "#{market_path}.json", params: bid_fields.merge(share_verified_tier: 1_000_000), headers: badge_headers
  launch_assert!(badge_session.response.status == 422, "a member cannot post a verification tier above the one reviewed")
  badge_session.post "#{market_path}.json", params: bid_fields.merge(share_verified_tier: 500_000), headers: badge_headers
  launch_assert!(badge_session.response.status == 200, "a reviewed member can choose to display their verified tier")
  badge_id = badge_session.response.parsed_body.fetch("id")
  guest.get "#{market_path}.json"
  badge_row = guest.response.parsed_body.dig("boards", "buy").find { |entry| entry["id"] == badge_id }
  launch_assert!(badge_row["verified_tier_usd"] == 500_000 && !guest.response.body.match?(/57932101|Private proof for badge check|shared_verification/),
    "the board exposes only the opted-in tier alongside the public bid")
  badge_session.post "#{market_path}.json", params: bid_fields.merge(side: "sell", exemption: "rule-144", title: "Unreviewed holding #{namespace}",
    share_verified_tier: 500_000), headers: badge_headers
  launch_assert!(badge_session.response.status == 422, "buying capacity cannot be shared as verification of a sell holding")
  DiscourseSvdex::InterestVerification.revoke!(reviewed, staff)
  guest.get "#{market_path}.json"
  badge_row = guest.response.parsed_body.dig("boards", "buy").find { |entry| entry["id"] == badge_id }
  launch_assert!(!badge_row.key?("verified_tier_usd"), "a revoked review loses its public badge while the bid stays open")
  badge_session.delete "#{market_path}/#{badge_id}.json", headers: badge_headers

  guest.get "/securities-activity/#{board_key}.json"
  launch_assert!(guest.response.parsed_body.fetch("details").empty?, "aggregate consent alone does not publish individual terms")
  member.put "/securities-activity/reviews/#{sell.id}.json", params: { approved: "1" }, headers: member_headers
  launch_assert!(member.response.status == 403, "members cannot approve public detail")
  [sell, debt].each do |row|
    admin.put "/securities-activity/reviews/#{row.id}.json", params: { approved: "1" }, headers: staff_headers
    launch_assert!(admin.response.status == 200, "staff can approve an opted-in eligible detail")
  end
  launch_assert!(sell.reload.market_activity_at < sell.updated_at, "Reviewing an already aggregated indication does not bump market activity")
  guest.get "/securities-activity/#{board_key}.json"
  details = guest.response.parsed_body.fetch("details")
  launch_assert!(details.one? && details.first["security_class"] == "Class A preferred" &&
    !guest.response.body.include?(two.username) && !guest.response.body.include?("private identifier"),
    "approved detail shows specific class and amount without identity or private round reference")
  debt_board = launch_rows(guest, q: "Senior notes due 2032")
  launch_assert!(debt_board.one? && debt_board.first.values_at("id", "sell_cents") == ["profile-#{debt_company.id}", "30000"],
    "published class search returns the company-level row")
  note = launch_interest!(one, profile: company, side: "sell", instrument_type: "debt", security_class: "Junior notes",
    detail_consent_at: Time.current, amount_cents: 15_000)
  launch_review!(staff, note)
  admin.put "/securities-activity/reviews/#{note.id}.json", params: { approved: "1" }, headers: staff_headers
  launch_assert!(admin.response.status == 200, "staff can approve a second class for the same company")
  consolidated = launch_rows(guest, q: company.name)
  launch_assert!(consolidated.one? && consolidated.first.values_at("buy_cents", "sell_cents") == %w[10000 35000],
    "All combines eligible classes into one company-level row")
  launch_assert!(consolidated.first["instrument_types"] == %w[debt equity],
    "All reports every published instrument type without duplicating the company row")
  launch_assert!(consolidated.first["summary"] == company.summary,
    "All uses the authorized company profile description")
  legacy_id = "profile-#{debt_company.id}-#{Digest::SHA256.hexdigest('debt:senior notes due 2032')[0, 20]}"
  guest.get "/securities-activity/#{legacy_id}.json"
  launch_assert!(guest.response.status == 200 && guest.response.parsed_body["security_class"] == "Senior notes due 2032",
    "saved instrument-specific detail links continue to work")
  buy.update!(withdrawn_at: Time.current)
  launch_assert!(launch_rows(guest, q: company.name).first["buy_cents"].nil?, "withdrawal immediately disappears from totals")

  tag = Tag.create!(name: "launch-offering-#{namespace}")
  TagGroup.find_by_name_insensitive("Companies").tags << tag
  company.update!(facts: company.facts.merge("company_tag_id" => tag.id))
  build_offering = ->(label, category_id) do
    tags = [tag.name, category_id.to_i == SiteSetting.svdex_public_offerings_category_id.to_i ? "506c" : "506b"]
    PostCreator.create!(staff, title: "#{label} #{namespace}", raw: "Offering details for the local request check.",
      category: category_id, tags: tags, skip_validations: true).topic
  end
  first = build_offering.call("First offering", SiteSetting.svdex_public_offerings_category_id)
  second = build_offering.call("Second offering", SiteSetting.svdex_public_offerings_category_id)
  restricted_offering = build_offering.call("Restricted offering", SiteSetting.svdex_private_offerings_category_id)
  guest.get "/company-profiles.json", params: { kind: "all", name: company.name, svdex_screener: "1", order: "svdex_market_activity" }
  market_date = guest.response.parsed_body.fetch("profiles").first.dig("company", "market_activity_at")
  launch_assert!(market_date == second.created_at.utc.iso8601(3),
    "Screener activity includes public offering publication but excludes newer restricted offerings")
  update = PostCreator.create!(staff, title: "Public company update #{namespace}", raw: "A company update for activity ranking verification.",
    category: SiteSetting.svdex_introductions_category_id, tags: [tag.name], created_at: second.created_at + 2.seconds, skip_validations: true).topic
  guest.get "/company-profiles.json", params: { kind: "all", name: company.name, svdex_screener: "1", order: "svdex_market_activity" }
  market_date = guest.response.parsed_body.fetch("profiles").first.dig("company", "market_activity_at")
  launch_assert!(market_date == update.created_at.utc.iso8601(3), "Screener activity includes newer public company updates")
  resale = build_offering.call("Resale listing", SiteSetting.svdex_public_offerings_category_id)
  resale.custom_fields[DiscourseSvdex::DEAL_TYPE_FIELD] = "secondary"
  resale.save_custom_fields
  closed = build_offering.call("Closed offering", SiteSetting.svdex_public_offerings_category_id)
  closed.update!(closed: true)
  guest.get "/company-profiles.json", params: { kind: "all", name: namespace, svdex_screener: "1", svdex_open: "yes" }
  open_rows = guest.response.parsed_body.fetch("profiles")
  launch_assert!(open_rows.size == 1 && open_rows.first.dig("company", "open_offerings") == 2 &&
    open_rows.first.dig("company", "open_offerings_url").ends_with?("?svdex_active=1"),
    "Open offerings count and filter exclude private, closed and resale listings")
  guest.get "/company-profiles.json", params: { kind: "all", name: namespace, svdex_screener: "1" }
  ranked = guest.response.parsed_body.fetch("profiles")
  launch_assert!(ranked.first.dig("profile", "id") == company.id && ranked.index { |row| row.dig("profile", "id") == primary.id } < ranked.index { |row| row.dig("profile", "id") == expired.id },
    "Deal availability ranks open offerings ahead of buy-only interest and quiet profiles")
  company.update!(facts: company.facts.merge("stage" => "Series C"))
  primary.update!(facts: primary.facts.merge("stage" => "Series D+"))
  expired.update!(facts: expired.facts.merge("stage" => "Main Street"))
  directory_query = { kind: "all", name: namespace, svdex_screener: "1" }
  guest.get "/company-profiles.json", params: directory_query.merge(svdex_stage: "Series C+")
  launch_assert!(guest.response.parsed_body.fetch("profiles").map { |row| row.dig("profile", "id") } == [company.id, primary.id],
    "Series C+ includes C and later-stage companies in deal-availability order")
  guest.get "/company-profiles.json", params: directory_query.merge(svdex_stage: "Main Street")
  launch_assert!(guest.response.parsed_body.fetch("profiles").map { |row| row.dig("profile", "id") } == [expired.id],
    "Market segment tabs match explicit classifications")
  launch_assert!(DiscourseSvdex::CompanyDirectory.validate!("stage", "Upper middle market") == "Upper middle market",
    "Staff can save an explicit market segment on a company")
  updates_category = Category.find(SiteSetting.svdex_introductions_category_id)
  create_update = ->(label, tags) do
    PostCreator.create!(staff, title: "#{label} #{namespace}", raw: "Company operations update with a published milestone.",
      category: updates_category.id, tags: tags, skip_validations: true, skip_jobs: true).topic
  end
  company_update = create_update.call("Company milestone", [tag.name])
  create_update.call("Unrelated update", [])
  hidden_update = create_update.call("Hidden update", [tag.name])
  hidden_update.first_post.update_columns(hidden: true)
  detail = ->(topic) { "/securities-activity/offering-#{topic.id}.json" }
  entry = ->(topic) { "/securities-offerings/#{topic.id}/interest" }
  guest.get detail.call(restricted_offering)
  launch_assert!(guest.response.status == 404 && !guest.response.body.include?(restricted_offering.title),
    "an anonymous visitor cannot read a private offering through Securities detail")
  admin.get detail.call(restricted_offering), headers: staff_headers
  launch_assert!(admin.response.status == 200 && admin.response.parsed_body["private_offering"] == true,
    "authorized private offering detail exposes its private marker")
  first.first_post.update_columns(cooked: '<p>Offering details with a <a href="/companies">directory link</a>.</p><p><img src="/example.png"></p>')
  guest.get detail.call(first)
  offering_detail = guest.response.parsed_body
  launch_assert!(guest.response.status == 200 && offering_detail["documents"].include?("Offering details") &&
    offering_detail["allow_public_interest"] && offering_detail["interest_endpoint"].nil?,
    "public offering detail preserves the source documents and the public bid entry point")
  information = Nokogiri::HTML5.fragment(offering_detail.fetch("additional_information"))
  launch_assert!(information.at_css("a")["href"] == "/companies" && information.at_css("img").nil?,
    "offering information retains text and links and omits embedded images")
  launch_assert!(offering_detail.dig("issuer_profile", "name") == company.name &&
    offering_detail.dig("issuer_profile", "url") == company.profile_url &&
    offering_detail.dig("issuer_profile", "stage") == "Series C" &&
    offering_detail.fetch("updates").pluck("id").sort == [update.id, company_update.id].sort && offering_detail["updates_url"].include?(tag.slug),
    "offering detail shows the issuer and its visible tagged updates only")

  request = { amount: "321.00", currency: "USD", confirmation: "nonbinding-public-v1",
    instrument_type: "equity", security_class: "Series A preferred", public_detail: "1" }
  historical = { company_profile_id: company.id, listing_scoped: true, amount_cents: 25_000,
    currency: "USD", instrument_type: "equity", security_class: "Series A preferred", expires_at: 30.days.from_now }
  [first, second].each do |offering|
    member.put "#{entry.call(offering)}/buy.json", params: { interest: request }, headers: member_headers
    launch_assert!(member.response.status == 403, "the legacy endpoint rejects new private offering interest")
    DiscourseSvdex::InterestIndication.create!(historical.merge(user: one, topic: offering, side: "buy", market: "primary"))
    member.put "#{entry.call(offering)}/buy.json", params: { interest: request }, headers: member_headers
    launch_assert!(member.response.status == 200, "member can edit historical interest for their selected offering")
  end
  scoped = DiscourseSvdex::InterestIndication.find_by!(user: one, topic: first, side: "buy", listing_scoped: true)
  launch_assert!(buy.reload.withdrawn_at && DiscourseSvdex::InterestIndication.where(user: one, listing_scoped: true).count == 2,
    "two offerings and issuer-wide interest keep independent records")
  member.get detail.call(first), headers: member_headers
  launch_assert!(member.response.parsed_body["details"].first.values_at("mine", "private_entry") == [true, true],
    "the author sees their unpublished offering entry")
  member.get "#{entry.call(first)}.json", headers: member_headers
  launch_assert!(member.response.parsed_body["interest"].first.values_at("amount_cents", "market") == [32100, "primary"],
    "the owner editor receives exact cents and the offering market")
  other.get "#{entry.call(first)}.json", headers: other_headers
  launch_assert!(other.response.parsed_body["interest"].empty?, "the editor returns only its current member's records")
  DiscourseSvdex::InterestIndication.create!(historical.merge(user: two, topic: first, side: "sell", market: "secondary"))
  other.put "#{entry.call(first)}/sell.json", params: { interest: request.merge(confirmation: "nonbinding") }, headers: other_headers
  launch_assert!(other.response.status == 200 && other.response.parsed_body["interest"].values_at("side", "market") == %w[sell secondary],
    "selling interest is independent and stays secondary on a primary offering")
  DiscourseSvdex::InterestIndication.create!(historical.merge(user: three, topic: first, side: "buy",
    market: "primary", amount_cents: 75_500))
  launch_review!(staff, DiscourseSvdex::InterestIndication.find_by!(user: three, topic: first, side: "buy"))
  guest.get detail.call(first)
  offering_detail = guest.response.parsed_body
  launch_assert!(offering_detail["details"].empty? && offering_detail["buy_aggregate_only"] && offering_detail["buy_cents"] == "32100",
    "aggregate-only buy interest counts without including unshared amounts")
  admin.put "/securities-activity/reviews/#{scoped.id}.json", params: { approved: "1" }, headers: staff_headers
  launch_assert!(admin.response.status == 200, "staff can approve a consented and verified listing entry")
  guest.get detail.call(first)
  offering_detail = guest.response.parsed_body
  launch_assert!(offering_detail["details"].map { |row| row.values_at("amount_cents", "mine") } == [["32100", false]] &&
    !offering_detail["buy_aggregate_only"] && offering_detail["buy_cents"] == "32100" &&
    !guest.response.body.include?(one.username), "only approved public buy interest appears anonymously")
  guest.get detail.call(second)
  launch_assert!(guest.response.parsed_body["details"].empty?, "an approved entry does not appear on another offering")
  key = "profile-#{company.id}"
  member.get "/discovery-reports/targets.json", params: { kind: "company", q: company.name }, headers: member_headers
  launch_assert!(member.response.status == 200 && member.response.parsed_body["items"].any? { |item| item["id"] == key },
    "discovery matches an existing canonical company")
  report_body = -> {
    { kind: "company", report: { reference: SecureRandom.uuid, target_key: key, description: "A private source and useful canonical match." } }
  }
  submissions = [[member, member_headers], [other, other_headers]].map do |session, headers|
    body = report_body.call
    2.times do
      session.post "/discovery-reports.json", params: body, headers: headers
      launch_assert!(session.response.status == 200 && session.response.parsed_body["reference"] == body[:report][:reference],
        "private report returns a durable receipt on submit and retry")
    end
    body[:report][:reference]
  end
  guest.get "/discovery-reports.json"
  launch_assert!([403, 404].include?(guest.response.status), "guests cannot see reports")
  other.get "/discovery-reports.json", params: { staff: "1" }, headers: other_headers
  launch_assert!(other.response.status == 403, "members cannot open the review queue")
  other.get "/discovery-reports.json", headers: other_headers
  launch_assert!(other.response.parsed_body["items"].pluck("reference") == [submissions.last], "members see only their report statuses")

  cutoff = 1.hour.from_now
  submissions.each do |reference|
    admin.put "/discovery-reports/#{reference}.json",
      params: { review: { status: "accepted", reason: "Matched existing record", cutoff_at: cutoff.iso8601, carry_pool_bps: 75 } }, headers: staff_headers
    launch_assert!(admin.response.status == 200 && admin.response.parsed_body["url"] == company.profile_url,
      "multiple qualifying contributors can be approved against the same published record")
  end
  window = DiscourseSvdex::DiscoveryWindow.find_by!(target_key: key)
  launch_assert!(window.cutoff_at.to_i == cutoff.to_i && window.carry_pool_bps == 75, "cutoff and optional proposed sponsor-carry cap are stored once")
  window.update!(cutoff_at: 1.second.ago)
  other.post "/discovery-reports.json", params: report_body.call, headers: other_headers
  launch_assert!(other.response.status == 400, "the canonical cutoff closes new matched submissions")
  admin.put "/discovery-reports/#{submissions.last}.json",
    params: { review: { status: "disputed", reason: "Contributor disputed the match" } }, headers: staff_headers
  launch_assert!(admin.response.status == 200 && admin.response.parsed_body["review_events"].pluck("to") == %w[accepted disputed],
    "disputes preserve the prior review decision")
  confidential = "Private financing #{namespace}"
  member.post "/discovery-reports.json", params: { kind: "security", report: {
    reference: SecureRandom.uuid, name: confidential, issuer_name: company.name,
    security_class: "Series A preferred", round_name: "2026 round", description: "Possible 506(b) opportunity for internal review only.",
  } }, headers: member_headers
  launch_assert!(member.response.status == 200 && !Topic.exists?(title: confidential) &&
    !guest.response.body.include?(confidential), "an unlisted financing report stays private")

  news = Category.find_by!(slug: "topics")
  staff.update!(name: "Local Topic Writer")
  updates = ["The company launched its first facility. [Source](https://example.invalid/news)", "The company opened its application period."]
  topics = updates.each_with_index.map do |body, i|
    author = i.zero? ? staff : two
    post = PostCreator.create!(author, title: "Local news behavior check #{namespace} #{i}", raw: body, category: news.id, tags: ["community"], skip_validations: true)
    post.topic
  end
  PostCreator.create!(three, topic_id: topics.first.id, raw: "What were the criteria for selecting the new facility?")
  guest.get "/topics-feed.json", params: { q: "launched its first facility" }
  matched = guest.response.parsed_body.fetch("items")
  launch_assert!(guest.response.status == 200 && matched.pluck("id") == [topics.first.id] &&
    matched.first["replies"] == 1 && matched.first["date"].present?,
    "Topics search matches the opening post and returns its reply count and creation time")
  member.post "/voting/vote", params: { topic_id: topics.first.id }, headers: member_headers
  launch_assert!(member.response.status == 200 && topics.first.tags.exists?(name: "community"), "Topics uses native upvotes on tagged posts")
  member.get "/topics-feed.json", headers: member_headers
  signed_in_row = member.response.parsed_body.fetch("items").find { |item| item["id"] == topics.first.id }
  launch_assert!(member.response.status == 200 && signed_in_row.values_at("voted", "vote_count") == [true, 1],
    "A signed-in member sees their vote and the current count")
  guest.get "/topics-feed.json", params: { view: "top" }
  news_rows = guest.response.parsed_body["items"].select { |item| topics.map(&:id).include?(item["id"]) }
  attrs = news_rows.first || {}
  launch_assert!(news_rows.pluck("id") == topics.map(&:id) && attrs["cooked"].include?(updates.first.split(" [").first) &&
    attrs["title"] == topics.first.title && attrs["slug"] == topics.first.slug &&
    attrs["excerpt"] == topics.first.excerpt && attrs["url"] == topics.first.relative_url &&
    !attrs.key?("tags") && news_rows.pluck("vote_count") == [1, 0],
    "Top publishes native vote counts, titles, and excerpts without tags")
  first_author_name = SiteSetting.enable_names? ? staff.name : staff.username
  first_author_url = staff.relative_url if Guardian.new.can_see_profile?(staff)
  launch_assert!(news_rows.pluck("author_name") == [first_author_name, two.username] && attrs["author_url"] == first_author_url &&
    (first_author_url ? attrs.dig("author", "avatar_template") == staff.avatar_template : attrs["author"].nil?),
    "Topics attributes the opening post to its author and exposes profile details when visible")
  guest.get "/topics-feed.json"
  launch_assert!(guest.response.parsed_body["items"].pluck("id").intersection(topics.map(&:id)) == topics.reverse.map(&:id),
    "Latest is the default chronological Topics view")
  member.post "/voting/unvote", params: { topic_id: topics.first.id }, headers: member_headers
  launch_assert!(member.response.status == 200 && member.response.parsed_body["vote_count"] == 0,
    "Removing an upvote returns the updated count")
  raise ActiveRecord::Rollback
end
