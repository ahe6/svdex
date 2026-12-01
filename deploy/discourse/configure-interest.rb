# frozen_string_literal: true
# Native configuration shared by marketplace setup and the local preview.
local = GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
production = GlobalSetting.hostname == "svdex.com" && ENV["SVDEX_CONFIGURE_MARKETPLACE"] == "1"
staging = GlobalSetting.hostname == "staging.svdex.com" && ENV["SVDEX_STAGING_SETUP"] == "1" && SiteSetting.disable_emails == "yes" && SiteSetting.login_required && !SiteSetting.allow_new_registrations
abort "Local setup or explicit deployment configuration required" unless local || production || staging

actor = local ? User.find_by!(username: "svdex") : User.find_by_email(ENV.fetch("DISCOURSE_DEVELOPER_EMAILS").split(",").first.strip)
raise "Active administrator required" unless actor&.admin? && actor.active?

ActiveRecord::Base.transaction do
  discussion = Category.find_by!(slug: "discussion", parent_category_id: nil)
  discussion.update!(name: "Discussion") unless discussion.name == "Discussion"

  direction = TagGroup.find_by_name_insensitive("Interest direction") || TagGroup.new(name: "Interest direction")
  direction.assign_attributes(one_per_topic: true, permissions: { "everyone" => :full })
  direction.save!
  direction.tags = %w[buy-interest sell-interest].map { |name| Tag.find_or_create_by!(name: name) }

  verification = TagGroup.find_by_name_insensitive("Interest verification") || TagGroup.new(name: "Interest verification")
  verification.permissions = { "everyone" => :readonly, "staff" => :full }
  verification.save!
  verification.tags = [Tag.find_or_create_by!(name: "verified")]

  category = Category.find_by(slug: "interest", parent_category_id: nil) || Category.new(user: actor)
  raise "Interest must be an existing public category or a new category" if category.persisted? && category.read_restricted?
  category.assign_attributes(name: "Buying & Selling", slug: "interest", color: "00897B", text_color: "FFFFFF")
  category.set_permissions("everyone" => :full)
  category.save!
  exemptions = TagGroup.find_by_name_insensitive("Offering exemptions")
  if exemptions
    DiscourseSvdex::OfferingStructure::RESALE_EXEMPTIONS.each_key do |name|
      tag = Tag.find_or_create_by!(name: name)
      exemptions.tags << tag unless exemptions.tags.exists?(tag.id)
    end
  end
  category.update!(
    description: "Post public buy or sell interest in a company, fund, or security. Staff may add the verified tag after review.",
    allow_global_tags: false,
    allowed_tag_groups: [direction.name, verification.name, exemptions&.name].compact,
    required_tag_groups: [{ "name" => direction.name, "min_count" => 1 }],
  )
  if (private_asks = DiscourseSvdex::DealVisibility.configure_asks!(actor)) && exemptions
    exemptions.category_ids = (exemptions.category_ids + [category.id, private_asks.id]).uniq
  end
end
DiscourseTagging.clear_cache!
puts "Configured Discussion and the public Buying & Selling category."
