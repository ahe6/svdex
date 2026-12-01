# frozen_string_literal: true

# Opt-in layout data. Never called by release or installation scripts.
abort "Local setup only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"

svdex = DiscourseSvdex
profiles = svdex::Prototypes::CompanyProfileRecord
svdex::Prototypes::CompanyProfiles.setup!
abort "Local public interest totals must already be enabled" unless svdex::InterestIndication.public_totals?
actor = User.find_by!(username: "svdex", admin: true)
topics_category = Category.find_by!(slug: "topics", parent_category_id: nil, read_restricted: false)
private_offerings = svdex::DealVisibility.private_offerings
abort "Private offerings category required" unless private_offerings

def browse_profile(model, slug, name, kind, summary, facts, account: nil)
  record = model.find_or_initialize_by(kind: kind, slug: slug)
  if record.persisted?
    raise "Fixture name collision on #{slug}" unless record.name == name && record.kind == kind &&
      record.catalog_key.blank? && (record.official_account_id.nil? || record.official_account_id == account&.id)
    record.update!(summary: summary, facts: record.facts.merge(facts), official_account: account)
    return record
  end

  group_name, tag_key = kind == "people" ? ["People", "topic_tag_id"] : ["Companies", "company_tag_id"]
  group = TagGroup.find_by_name_insensitive(group_name) || TagGroup.create!(name: group_name)
  tag = Tag.find_by(name: slug) || Tag.create!(name: slug)
  group.tags << tag unless group.tags.exists?(tag.id)
  record.update!(name: name, kind: kind, summary: summary, listed: true, official_account: account,
    facts: facts.merge(tag_key => tag.id))
  record
end

def browse_account(index)
  name = ["Iris Navarro", "Theo Raman", "Nadia Serrano", "Amara Okafor", "Julian Ortega"].fetch(index - 1)
  username = name.downcase.tr(" ", "_")
  email = "browse_layout_#{index}@example.invalid"
  user = User.find_by_username(username)
  if user
    raise "Unexpected fixture account" unless user.email == email && !user.staff?
  else
    user = User.create!(username: username, email: email, password: SecureRandom.hex(32),
      name: name, active: true, approved: true, trust_level: 2)
  end
  user.user_option.update!(chat_enabled: true, allow_private_messages: true)
  user
end

def browse_people(profiles)
  accounts = (1..5).map { |index| browse_account(index) }
  people = [
    ["iris-navarro", "Iris Navarro", "Robotics founder taking confined-space inspections from shipyard trials into daily maintenance work.", "Founder", "Oakland, CA", "Meridian Automation\nWestshore Controls", "Iris founded Keelwind after working on inspection tooling for marine and industrial teams. She leads field deployments and advises Harborlight on monitoring equipment at remote sites."],
    ["theo-raman", "Theo Raman", "Builds lender and developer partnerships for distributed energy and storage projects.", "Co-founder", "San Francisco, CA", "Redwood Utility Cooperative", "Theo leads commercial partnerships at Harborlight Energy. He previously worked with a regional utility on distributed generation procurement and project underwriting."],
    ["nadia-serrano", "Nadia Serrano", "Growth investor focused on founder-led industrial software and technical services.", "Managing Partner", "Palo Alto, CA", "Mesa Industrial Partners\nBay Foundry Network", "Nadia leads Breakwater Industrial Partners and serves on Harborlight’s board. Her work with portfolio teams focuses on the first enterprise sales hires and customer renewals."],
    ["amara-okafor", "Amara Okafor", "Materials engineer developing thermal packaging for power electronics and optical sensors.", "Co-founder", "Fremont, CA", "Northstar Instruments\nWestshore Controls", "Amara co-founded Reticle Materials after working on thermal reliability at Northstar Instruments. She now runs customer qualification on Reticle’s Fremont pilot line."],
    ["julian-ortega", "Julian Ortega", "Builds maintenance software for field teams working across plants with unreliable coverage.", "Founder", "San Jose, CA", "Keelwind Robotics\nMeridian Automation\nWestshore Controls", "Julian founded Relayframe after building inspection reporting tools at Keelwind. He works with maintenance crews that need to keep records and assign repairs without a network connection."],
  ].zip(accounts).map do |(slug, name, summary, role, location, history, description), account|
    browse_profile(profiles, slug, name, "people", summary,
      { "role" => role, "location" => location, "past_affiliations" => history, "description" => description }, account: account)
  end
  [people, accounts]
end

def browse_topic(key, actor, category, title, raw, refresh_copy: false, **fields)
  topic = TopicCustomField.find_by(name: "svdex_source_id", value: "browse-layout-#{key}")&.topic
  if topic
    raise "Fixture topic moved or changed owner" unless topic.category_id == category.id && topic.user_id == actor.id
    if refresh_copy && (topic.title != title || topic.first_post.raw != raw)
      revised = PostRevisor.new(topic.first_post).revise!(actor, { title: title, raw: raw },
        skip_validations: true, bypass_bump: true)
      raise "Could not update fixture topic #{key}" unless revised
    end
    return topic
  end

  topic = PostCreator.create!(actor, title: title, raw: raw, category: category.id,
    skip_validations: true, skip_jobs: true, skip_rate_limits: true, **fields).topic
  topic.custom_fields["svdex_source_id"] = "browse-layout-#{key}"
  topic.save_custom_fields
  topic
end

def browse_reply(key, topic, author, raw)
  existing = PostCustomField.find_by(name: "svdex_browse_reply", value: key)&.post
  if existing
    raise "Fixture reply changed topic or author" unless existing.topic_id == topic.id && existing.user_id == author.id
    return existing if existing.raw == raw

    raise "Could not update fixture reply #{key}" unless PostRevisor.new(existing).revise!(author, { raw: raw }, skip_validations: true, bypass_bump: true)
    return existing
  end

  post = PostCreator.create!(author, topic_id: topic.id, raw: raw, skip_validations: true, skip_jobs: true, skip_rate_limits: true)
  post.custom_fields["svdex_browse_reply"] = key
  post.save_custom_fields
  post
end

def browse_chat(channel, messages)
  messages.each do |author, text|
    next if channel.chat_messages.exists?(user_id: author.id, message: text)

    message = channel.chat_messages.build(user: author, message: text)
    message.cook
    message.save!
  end
  channel.update_last_message_id!
end

ActiveRecord::Base.transaction do
  people, accounts = browse_people(profiles)
  sectors = svdex::CompanyDirectory.tag_options("Sectors", Guardian.new).index_by { |tag| tag[:name] }
  companies = [
    ["keelwind-robotics", "Keelwind Robotics", "Compact inspection robots that document welds and corrosion in confined industrial spaces.", "hardware", "Series A", 14_500_000, 54_000_000, people[0], "Keelwind builds mobile robots for spaces that are difficult for crews to inspect. At its first shipyard deployment, the team is comparing repeatable weld imagery with manual inspections. Its software gives maintenance crews a record of what changed between visits."],
    ["harborlight-energy", "Harborlight Energy", "Underwriting and operating software for distributed energy and standalone battery projects.", "energy", "Series B", 27_000_000, 105_000_000, people[1], "Harborlight gives battery and distributed energy developers a single model for dispatch revenue, site costs, and lender terms. Teams can compare financing options before construction and then use the same assumptions to track performance once a site is operating."],
    ["reticle-materials", "Reticle Materials", "Thermal packaging for low-volume power electronics, optical sensors, and other specialty chips.", "hardware", "Seed", 4_200_000, 21_000_000, people[3], "Reticle’s Fremont pilot line lets customers qualify packaging on small runs before committing to volume production. The team is starting with power electronics and optical sensors that need to survive repeated thermal cycling."],
    ["relayframe-systems", "Relayframe Systems", "Offline-first maintenance reporting for industrial crews working across plants and remote sites.", "software", "Growth", 62_000_000, 230_000_000, people[4], "Relayframe records inspections, incidents, and repair assignments where cellular coverage is unreliable. The latest workflow preserves timestamps and attached photos when records sync, giving supervisors a usable shift handover."],
  ].map do |slug, name, summary, sector, stage, funding, valuation, person, description|
    team = [{ "profile_id" => person.id, "role" => person.facts.fetch("role") }]
    if person == people[1]
      team.concat([{ "profile_id" => people[0].id, "role" => "Technical advisor" },
        { "profile_id" => people[2].id, "role" => "Board member" }])
    end
    facts = { "sector_tag_id" => sectors[sector]&.fetch(:id), "stage" => stage,
      "total_funding_usd" => funding, "last_valuation_usd" => valuation, "headquarters_country" => "United States",
      "description" => description, "profile_key_people" => team }
    browse_profile(profiles, slug, name, "companies", summary, facts)
  end
  keelwind, harborlight, reticle, relayframe = companies

  managers = [{ "profile_id" => people[2].id, "role" => "Managing Partner" }]
  breakwater = browse_profile(profiles, "breakwater-industrial-partners", "Breakwater Industrial Partners", "companies",
    "Independent manager investing in industrial software, technical services, and equipment.",
    { "description" => "Breakwater works with founder-led industrial businesses that are ready to expand sales or add operating capacity. Its team manages an equity fund and a separate equipment credit fund.",
      "headquarters_country" => "United States", "profile_key_people" => managers })
  manager = [{ "profile_id" => breakwater.id, "role" => "Manager" }]
  fund = browse_profile(profiles, "breakwater-industrial-fund-i", "Breakwater Industrial Fund I", "funds",
    "Growth equity for profitable industrial software and technical services companies.",
    { "strategy_focus" => "Growth", "aum_usd" => 82_000_000, "vintage_year" => 2025,
      "fund_life" => "10-year term", "headquarters_country" => "United States", "fund_domicile" => "Delaware",
      "manager_name" => breakwater.name, "profile_key_people" => managers, "profile_related_entities" => manager,
      "description" => "The fund takes growth positions in companies selling software or technical services to industrial operators. Breakwater works with the founders on commercial hiring, renewals, and expansion into adjacent markets." })
  credit = browse_profile(profiles, "breakwater-equipment-credit-fund-i", "Breakwater Equipment Credit Fund I", "funds",
    "Asset-backed credit for manufacturers buying or upgrading production equipment.",
    { "strategy_focus" => "Private Credit", "aum_usd" => 46_000_000, "vintage_year" => 2026,
      "fund_life" => "7-year term", "fund_domicile" => "Delaware", "headquarters_country" => "United States",
      "manager_name" => breakwater.name, "profile_key_people" => managers, "profile_related_entities" => manager,
      "description" => "The fund finances equipment purchases at small and mid-sized manufacturers. It underwrites each loan against the equipment, expected utilization, and the borrower’s operating cash flow." })

  public_offerings = Category.find_by!(id: SiteSetting.svdex_public_offerings_category_id, read_restricted: false)
  browse_topic("offering-breakwater-growth", actor, public_offerings,
    "Breakwater Industrial Fund I — Growth commitments",
    "Breakwater is accepting additional commitments for its industrial growth fund. The team is evaluating investments in maintenance software, industrial testing, and technical field services.\n\n[See the fund’s strategy and manager](#{fund.profile_url}).",
    tags: [Tag.find(fund.facts.fetch("company_tag_id")).name, "506c"], svdex_deal_type: "offering",
    svdex_instrument_type: "equity", svdex_terms: "Competitive", svdex_offering_size: "USD 2,000,000",
    svdex_minimum: "USD 25,000", created_at: 3.weeks.ago, refresh_copy: true)
  browse_topic("offering-harborlight-extension", actor, public_offerings, "Harborlight Energy — Series B extension",
    "The extension will fund new integrations for lender underwriting and operating reports for battery developers.\n\nHarborlight is prioritizing integrations that let existing lenders reuse a developer’s project model during diligence. [See Harborlight’s recent updates](#{harborlight.profile_url}?view=updates).",
    tags: [Tag.find(harborlight.facts.fetch("company_tag_id")).name, "506c"], svdex_deal_type: "offering",
    svdex_instrument_type: "equity", svdex_offering_size: "USD 6,000,000", svdex_funds_raised: "USD 2,400,000",
    svdex_minimum: "USD 50,000", svdex_post_money_valuation_usd: "105000000", created_at: 3.days.ago, refresh_copy: true)
  browse_topic("offering-relayframe-note", actor, public_offerings, "Relayframe Systems — 2030 equipment note",
    "Relayframe plans to finance field hardware and testing equipment for new maintenance deployments. Investors can review the note’s payment schedule in the offering terms.\n\n[See what Relayframe’s field teams have shipped](#{relayframe.profile_url}?view=updates).",
    tags: [Tag.find(relayframe.facts.fetch("company_tag_id")).name, "506c"], svdex_deal_type: "offering",
    svdex_instrument_type: "debt", svdex_offering_size: "USD 3,000,000", svdex_minimum: "USD 25,000",
    svdex_interest_rate: "8.5%", svdex_maturity_date: "2030-09-30", created_at: 6.days.ago, refresh_copy: true)
  [
    [keelwind, "Series A Preferred", "Preferred equity to scale robotic inspection deployments at industrial sites.",
      { svdex_instrument_type: "equity", svdex_offering_size: "USD 8,000,000", svdex_post_money_valuation_usd: "54000000", svdex_minimum: "USD 50,000" }],
    [reticle, "Seed SAFE", "Financing for a packaging pilot line and the first round of customer qualification.",
      { svdex_instrument_type: "safe", svdex_offering_size: "USD 3,500,000", svdex_valuation_cap: "USD 24,000,000", svdex_minimum: "USD 25,000" }],
  ].each do |company, instrument, summary, fields|
    tag = Tag.find(company.facts.fetch("company_tag_id"))
    body = if company == keelwind
      <<~MARKDOWN
        We plan to use the round to turn our shipyard pilot into a repeatable deployment. That includes building out field support and adapting the inspection software for different vessel layouts.

        Our [company profile](#{company.profile_url}) has the latest pilot update and background on the team.
      MARKDOWN
    else
      "Reticle plans to qualify two packaging designs on its Fremont pilot line before ordering production equipment. The first qualification runs cover thermal cycling, moisture exposure, and repeatability across batches.\n\n[Read Reticle’s company updates](#{company.profile_url}?view=updates)."
    end
    topic = browse_topic("offering-#{company.slug}", actor, private_offerings,
      "#{company.name} — #{instrument}", body,
      tags: [tag.name, "506b"], svdex_deal_type: "offering", svdex_summary: summary, refresh_copy: true, **fields)
    unless topic.tags.exists?(name: "506b")
      tags = topic.tags.pluck(:name) - svdex::OfferingStructure::EXEMPTION_TAGS + ["506b"]
      revised = PostRevisor.new(topic.first_post).revise!(actor, { tags: tags }, skip_validations: true, bypass_bump: true)
      raise "Could not label local offering" unless revised
    end
    if topic.custom_fields[svdex::DealVisibility::PREVIEW_FIELD].blank?
      topic.custom_fields[svdex::DealVisibility::PREVIEW_FIELD] = { "terms" => svdex::DealVisibility.preview_terms(topic) }
      topic.save_custom_fields
    end
  end

  [
    ["robot-pilot", "Keelwind Robotics begins a shipyard inspection pilot",
      "[Keelwind Robotics](#{keelwind.profile_url}) deployed its inspection robots at a Bay Area shipyard this week. The pilot starts with weld inspections in enclosed compartments that are difficult for crews to access."],
    ["energy-diligence", "Harborlight Energy adds battery financing to its platform",
      "[Harborlight Energy](#{harborlight.profile_url}) now supports financing for standalone battery projects. Developers can model dispatch revenue and compare lender terms alongside operating costs."],
    ["packaging-line", "Reticle Materials opens its semiconductor packaging pilot line",
      "[Reticle Materials](#{reticle.profile_url}) is taking in customer parts for qualification runs. The line handles small batches and can run thermal-cycle and humidity tests before customers commit to production tooling."],
    ["share-history", "Breakwater Industrial Partners hires a portfolio operations lead",
      "[Breakwater Industrial Partners](#{fund.profile_url}) has added an operations lead to work with its industrial software portfolio. The role will focus on pricing, customer renewals, and the first commercial hires at founder-led companies."],
    ["field-responses", "Relayframe Systems rolls out offline maintenance reporting",
      "[Relayframe Systems](#{relayframe.profile_url}) now lets technicians record inspections, attach photos, and assign repairs without a connection. Reports sync when crews are back online, with the original timestamps preserved."],
  ].each_with_index do |(key, title, raw), index|
    # Keep the original authors and links on existing feed topics.
    browse_topic(key, accounts[index % 3], topics_category, title, raw, refresh_copy: true)
  end

  updates_category = Category.find_by!(id: SiteSetting.svdex_introductions_category_id, read_restricted: false)
  keelwind_tag = Tag.find(keelwind.facts.fetch("company_tag_id"))
  browse_topic("keelwind-company-update", accounts[0], updates_category,
    "Keelwind starts the weld inspection phase",
    "The first shipyard deployment is now inspecting welds in two enclosed compartments. We’ll compare repeated passes with the yard’s manual checks and use the results to decide which inspection routes to add next.\n\n[See the team and deployment background](#{keelwind.profile_url}).",
    tags: [keelwind_tag.name], refresh_copy: true)
  company_tag = Tag.find(harborlight.facts.fetch("company_tag_id"))
  browse_topic("harborlight-company-update", accounts[1], updates_category,
    "Harborlight adds standalone battery projects",
    "Developers can now compare lender terms for standalone storage projects alongside projected dispatch revenue. The model accounts for battery degradation and downtime, and exports the assumptions used in each financing comparison.\n\n[See Harborlight’s company profile](#{harborlight.profile_url}).",
    tags: [company_tag.name], refresh_copy: true)
  [
    [reticle, accounts[3], "Reticle begins customer qualification on the Fremont pilot line", "Two customers have sent power electronics assemblies for thermal cycling. We’re running small batches so they can compare packaging designs before specifying a production process."],
    [relayframe, accounts[4], "Relayframe adds photo evidence to offline inspection reports", "Maintenance crews can attach photos to a repair assignment while offline. The original inspection time and attachments stay together when the crew reconnects."],
    [fund, accounts[2], "Breakwater Industrial Fund I publishes its portfolio operating priorities", "This quarter we’re working with teams on renewing the first enterprise contracts and deciding when to hire their first dedicated customer success leads."],
    [credit, accounts[2], "Breakwater Equipment Credit closes a machine-tool financing", "The fund financed a CNC line at a contract manufacturer. The underwriting compared the machine’s resale value with utilization and cash flow under the borrower’s existing orders."],
  ].each do |company, author, title, body|
    browse_topic("update-#{company.slug}", author, updates_category, title, "#{body}\n\n[View the profile](#{company.profile_url}).",
      tags: [Tag.find(company.facts.fetch("company_tag_id")).name], refresh_copy: true)
  end

  pilot = TopicCustomField.find_by!(name: "svdex_source_id", value: "browse-layout-keelwind-company-update").topic
  browse_reply("keelwind-repeatability", pilot, accounts[3], "Are you checking repeatability across different operators, or is the pilot still using the same team for each pass?")
  browse_reply("keelwind-next-pass", pilot, accounts[0], "We started with the same crew. For the next set of passes, a second operator will run the route from the same written procedure.")
  browse_reply("keelwind-field-record", pilot, actor, "It would be useful to see how those results change when the lighting and access points change between shifts.")

  [keelwind, harborlight].each do |company|
    TagUser.find_or_create_by!(tag_id: company.facts.fetch("company_tag_id"), user_id: actor.id) do |subscription|
      subscription.notification_level = TagUser.notification_levels.fetch(:watching_first_post)
    end
  end

  if SiteSetting.chat_enabled
    direct = Chat::CreateDirectMessageChannel.call(guardian: actor.guardian, params: { target_usernames: [accounts[3].username] })
    raise "Could not prepare the local Reticle chat" unless direct.success?

    browse_chat(direct[:channel], [[accounts[3], "The Fremont walkthrough will start with the thermal cycling station. Is there anything you’d like us to cover for first-time visitors?"],
      [actor, "A short explanation of what makes a package pass qualification would be helpful. I’ll bring the questions from the company update."]])
    lounge = Chat::CategoryChannel.find_by(name: "Lounge", chatable: Category.find_by!(slug: "discussion", read_restricted: false))
    if lounge
      browse_chat(lounge, [[accounts[4], "I’ve been comparing how maintenance crews handle inspections when they’re offline. Has anyone tried handing over the same checklist across plants?"],
        [accounts[0], "We’re trying that on the shipyard pilot. The part we keep revising is how the next operator records that they’ve checked the same weld."]])
    end
  end

  market_topics = svdex::MarketTopicsController
  [
    [keelwind, 0, "buy", "Series A preferred", 250_000, nil, "Interested in $250K of Keelwind Series A preferred",
      "Looking for up to $250,000 in the existing Series A preferred. Open to a smaller block if transfer approval is already in place."],
    [keelwind, 1, "sell", "Class A common", 150_000, nil, "Keelwind common shares available from an early holder",
      "I am exploring a $150,000 sale of Class A common shares. Open to offers on the full position or a smaller block."],
    [harborlight, 2, "buy", "Series B preferred", 500_000, 750_000, "Seeking Harborlight Series B preferred shares",
      "Interested in an existing Series B preferred position. Target size is $500,000 to $750,000, depending on price and transfer terms."],
    [harborlight, 0, "buy", "Senior secured notes due 2032", 250_000, 500_000, "Interested in Harborlight senior notes",
      "Looking for $250,000 to $500,000 of the senior secured notes due in 2032 at around par."],
    [harborlight, 1, "sell", "Series B preferred", 350_000, nil, "Harborlight Series B preferred block for sale",
      "Exploring a transfer of about $350,000 in Series B preferred. Open to discussing price and timing with a buyer."],
    [reticle, 2, "buy", "Seed preferred", 175_000, 250_000, "Reticle seed preferred interest",
      "Looking for $175,000 to $250,000 of seed preferred. I’d like to understand the pilot line’s qualification milestones and the company’s transfer process."],
    [relayframe, 4, "sell", "Class B common", 180_000, nil, "Relayframe common shares from an early employee",
      "Open to a transfer of approximately $180,000. I’d prefer one buyer who can coordinate with the company on the transfer window."],
    [credit, 1, "buy", "LP interest", 250_000, nil, "Interest in Breakwater Equipment Credit Fund I",
      "Considering an allocation of up to $250,000. I’d like to review how the fund measures equipment utilization and collateral coverage."],
  ].each_with_index do |(company, index, side, security, amount, maximum, title, description), slot|
    topic = browse_topic("company-market-#{slot}", accounts[index], market_topics.public_category,
      title, "Nonbinding #{side == 'buy' ? 'bid' : 'ask'} for [#{company.name}](#{company.profile_url}).\n\n#{description}",
      tags: [market_topics::TAGS.fetch(side)], refresh_copy: true)
    terms = { "security" => security, "amount_cents" => amount * 100, "max_amount_cents" => maximum && maximum * 100 }.compact
    topic.upsert_custom_fields(market_topics::TARGET_FIELD => "profile-#{company.id}", market_topics::TERMS_FIELD => terms.to_json)
    if slot == 1 && !topic.tags.exists?(name: "rule-144")
      tags = topic.tags.pluck(:name) | ["rule-144"]
      revised = PostRevisor.new(topic.first_post).revise!(actor, { tags: tags }, skip_validations: true, bypass_bump: true)
      raise "Could not label the resale fixture" unless revised
    end
  end

  [
    [harborlight, "buy", "Series B preferred", 150_000, 300_000, "Looking for Harborlight Series B preferred",
      "Seeking an existing Series B position. I would look at a block between $150,000 and $300,000."],
    [keelwind, "sell", "Class A common", 125_000, nil, "Keelwind common shares available for transfer",
      "Exploring a $125,000 transfer of Class A common. Interested in speaking with buyers looking for a smaller position."],
  ].each do |company, side, security, amount, maximum, title, description|
    tags = [market_topics::TAGS.fetch(side)]
    category = market_topics.public_category
    if side == "sell"
      category = svdex::DealVisibility.private_asks
      tags << "4a7"
      existing = TopicCustomField.find_by(name: "svdex_source_id", value: "browse-layout-account-market-sell")&.topic
      if existing && existing.user_id == actor.id && existing.category_id == market_topics.public_category.id
        revised = PostRevisor.new(existing.first_post).revise!(actor, { tags: tags }, skip_validations: true, bypass_bump: true)
        raise "Could not restrict the resale fixture" unless revised && existing.reload.category_id == category.id
      end
    end
    topic = browse_topic("account-market-#{side}", actor, category, title, description, tags: tags, refresh_copy: true)
    terms = { "security" => security, "amount_cents" => amount * 100, "max_amount_cents" => maximum && maximum * 100 }.compact
    topic.upsert_custom_fields(market_topics::TARGET_FIELD => "profile-#{company.id}", market_topics::TERMS_FIELD => terms.to_json)
  end

  # Keep enough entries on the existing local sign-in to exercise both previews.
  [
    [reticle, "buy", "Seed preferred", "Interested in Reticle Materials seed preferred", "Looking to learn about available allocations before the pilot line expands."],
    [relayframe, "buy", "Class B common", "Looking for Relayframe common shares", "Interested in a small existing position with a straightforward transfer process."],
    [fund, "buy", "LP interest", "Interest in a Breakwater fund allocation", "Interested in the fund’s growth strategy and the timing of a possible commitment."],
    [keelwind, "buy", "Series A preferred", "Looking to buy Keelwind Series A preferred", "I’d like to discuss an existing block and the issuer’s transfer process."],
    [harborlight, "sell", "Series B preferred", "Harborlight Series B shares available", "I’m open to discussing a transfer with an eligible buyer."],
    [relayframe, "sell", "Class B common", "Considering a Relayframe common share sale", "I’d like to connect with buyers interested in an existing common-share position."],
    [reticle, "sell", "Seed preferred", "Reticle seed preferred position available", "Open to discussing an existing seed-preferred position and the company’s transfer requirements."],
    [keelwind, "sell", "Class A common", "Keelwind Class A common position available", "I’d consider a transfer to a buyer who can work with the approval timeline."],
  ].each_with_index do |(company, side, security, title, description), index|
    topic = browse_topic("my-listings-#{side}-#{index}", actor, market_topics.public_category,
      title, "Nonbinding #{side == 'buy' ? 'bid' : 'ask'} for [#{company.name}](#{company.profile_url}).\n\n#{description}",
      tags: [market_topics::TAGS.fetch(side)], created_at: (21 + index).days.ago, refresh_copy: true)
    topic.upsert_custom_fields(market_topics::TARGET_FIELD => "profile-#{company.id}",
      market_topics::TERMS_FIELD => { "security" => security }.to_json)
  end

  [[keelwind, accounts[0]], [harborlight, accounts[2]]].each do |company, contributor|
    next if svdex::Discovery.exists?(company_profile_id: company.id, superseded_by_id: nil)

    svdex::Prototypes::CompanyRelationships.record_discovery!(company, actor,
      "provenance" => "discovered", "status" => "accepted", "contributor" => contributor.username,
      "listed_at" => Time.current.iso8601, "reason" => "Local layout fixture")
  end

  maya = profiles.find_by(slug: "maya-chen", name: "Maya Chen", kind: "people", catalog_key: nil)
  if maya
    unless svdex::Discovery.exists?(company_profile_id: maya.id, superseded_by_id: nil)
      svdex::Prototypes::CompanyRelationships.record_discovery!(maya, actor,
        "provenance" => "discovered", "status" => "accepted", "contributor" => accounts[2].username,
        "listed_at" => Time.current.iso8601, "reason" => "Local layout fixture")
    end
  end
  [
    ["northstar-instruments", "Northstar Instruments", "companies", "Compact optical instruments for lab teams that need repeatable measurements across benches.",
      "Northstar makes optical instruments for research labs. Its engineering team is now testing repeatability across benches and writing the calibration procedures that new installations will use."],
    ["svdex-fund-i", "SVDEX Opportunity Fund I", "funds", "Invests in software and infrastructure used to research and operate private capital markets.",
      "The fund focuses on tools for private-market research, deal workflows, and financial infrastructure. Its team evaluates adoption with practitioners before looking at how a product could scale."],
    ["maya-chen", "Maya Chen", "people", "Investor and former optical engineer focused on the tools private-market teams use every day.",
      "Maya is a partner at SVDEX Opportunity Fund I, where she researches financial infrastructure. Before investing she worked on optical instruments at Northstar and studied how research teams choose and adopt new tools."],
    ["daniel-park", "Daniel Park", "people", "Founder building the research workflows behind company profiles, funding histories, and offering discovery.",
      "Daniel works on company and offering discovery at SVDEX. His focus is making it easier for researchers to get from a company profile to the source behind a financing figure or a recent update."],
  ].each do |slug, name, kind, summary, description|
    profile = profiles.find_by(slug: slug, name: name, kind: kind, catalog_key: nil)
    profile&.update!(summary: summary, facts: profile.facts.merge("description" => description))
  end

  # Each indication and its capacity review belongs to disposable local
  # accounts. The sample board goes through the ordinary consent, coverage,
  # visibility and staff-review rules.
  [
    [keelwind, 0, "buy", "primary", 450_000],
    [keelwind, 1, "buy", "either", 1_150_000, "equity", "Series A preferred"],
    [keelwind, 2, "sell", "secondary", 275_000, "equity", "Class A common"],
    [harborlight, 1, "buy", "secondary", 725_000, "equity", "Series B preferred"],
    [harborlight, 0, "sell", "secondary", 360_000, "equity", "Series B preferred"],
    [harborlight, 2, "buy", "secondary", 2_250_000, "debt", "Senior secured notes due 2032"],
    [reticle, 1, "buy", "primary", 600_000],
    [relayframe, 2, "sell", "secondary", 950_000, "equity", "Class B common"],
    [fund, 0, "buy", "secondary", 400_000, "fund_interest", "Class A LP interest"],
    [fund, 2, "sell", "secondary", 160_000, "fund_interest", "Class A LP interest"],
  ].each do |company, index, side, market, amount, instrument, security_class|
    user = accounts.fetch(index)
    row = svdex::InterestIndication.find_or_initialize_by(user: user, company_profile: company, side: side)
    next if row.persisted? && row.expires_at > 1.day.from_now

    reference = "Local browse layout fixture"
    target = side == "sell" ? { target_type: "company", target_id: company.id } : {}
    review = svdex::InterestVerification.scope_for(user.id, side, target[:target_type], target[:target_id])
      .find_by(superseded_at: nil)
    if review.nil? || review.expires_on < Date.current + 1
      raise "Unexpected fixture capacity review" if review && review.evidence_reference != reference
      sell_terms = side == "sell" ? { holding_details: "Local fixture holding for #{security_class}" } : {}
      svdex::InterestVerification.record!(user, actor: actor, side: side, amount: "3000000.00",
        checked_on: Date.current.iso8601, expires_on: (Date.current + 60).iso8601,
        evidence_reference: reference, **target, **sell_terms)
    end

    row.update!(market: market, currency: "USD", amount_cents: amount * 100, instrument_type: instrument,
      security_class: security_class, aggregate_consent_at: Time.current,
      detail_consent_at: security_class && Time.current, detail_reviewed_at: security_class && Time.current,
      detail_reviewer_id: security_class && actor.id, expires_at: 30.days.from_now)
  end

  # Only the disposable browse-account posts opt in to the local badge examples.
  [[3, accounts[0], "buy", 1_000_000], [4, accounts[1], "sell", 500_000]].each do |slot, author, side, tier|
    topic = TopicCustomField.find_by!(name: "svdex_source_id", value: "browse-layout-company-market-#{slot}").topic
    next unless topic.user_id == author.id

    target_type, target_id = side == "sell" ? ["company", harborlight.id] : [nil, nil]
    review = svdex::InterestVerification.scope_for(author.id, side, target_type, target_id).find_by(superseded_at: nil)
    if review.nil? && side == "sell"
      review = svdex::InterestVerification.record!(author, actor: actor, side: side, amount: tier.to_s,
        checked_on: Date.current.iso8601, expires_on: (Date.current + 60).iso8601,
        evidence_reference: "Local browse layout fixture", holding_details: "Local fixture Series B preferred holding",
        target_type: target_type, target_id: target_id)
    end
    next unless review && !review.revoked_at && review.evidence_reference == "Local browse layout fixture" && review.amount_cents >= tier * 100

    terms = topic.custom_fields[market_topics::TERMS_FIELD]
    terms = terms.merge("shared_verification" => { "id" => review.id, "tier_usd" => tier })
    topic.upsert_custom_fields(market_topics::TERMS_FIELD => terms.to_json)
  end
end

DiscourseTagging.clear_cache!
Site.clear_anon_cache!
puts "Local browse content ready for Securities, Topics, Companies and People."
