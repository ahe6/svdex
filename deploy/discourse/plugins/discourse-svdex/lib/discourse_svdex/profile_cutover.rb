# frozen_string_literal: true
require_relative "../../app/models/discourse_svdex/offering_bid"

module DiscourseSvdex
  # Stage reviewed identity links and rehearse moving references separately.
  # Neither action confers authority to represent a profile.
  module ProfileCutover
    class Invalid < StandardError; end

    class Profile < ActiveRecord::Base
      self.table_name = "svdex_company_profile_records"
    end

    def self.stage!(mappings, apply: false)
      with_mappings(mappings, apply: apply) do
        linked = Profile.where.not(legacy_user_id: nil)
        legacy_ids = linked.select(:legacy_user_id)
        {
          linked_profiles: linked.count,
          unpublished_linked_profiles: linked.where(listed: false).count,
          unmapped_interest_rows: InterestIndication.where.not(organization_id: nil).where.not(organization_id: legacy_ids).count,
          unmapped_offering_bid_rows: OfferingBid.where.not(organization_id: legacy_ids).count,
          unmapped_discovery_rows: Discovery.where.not(entity_user_id: nil).where.not(entity_user_id: legacy_ids).count,
          unmapped_capacity_review_rows: InterestVerification.where(target_type: "account").where.not(target_id: legacy_ids).count,
          overlapping_interest_rows: interest_overlaps.count,
          overlapping_discovery_rows: discovery_overlaps.count,
        }
      end
    end

    def self.rehearse!(mappings)
      with_mappings(mappings) do |ids|
        raise Invalid, "Supply at least one reviewed mapping for rehearsal" if ids.empty?
        if interest_overlaps.where(organization_id: ids).exists? || discovery_overlaps.where(entity_user_id: ids).exists?
          raise Invalid, "Reconcile overlapping interest and discovery records before rehearsing this batch"
        end

        report = {
          moved_interest_rows: 0, moved_discovery_rows: 0,
          legacy_offering_bid_rows: OfferingBid.where(organization_id: ids).count,
          legacy_capacity_review_rows: InterestVerification.where(target_type: "account", target_id: ids).count,
        }
        Profile.where(legacy_user_id: ids).find_each do |profile|
          report[:moved_interest_rows] += InterestIndication.where(organization_id: profile.legacy_user_id)
            .update_all(organization_id: nil, company_profile_id: profile.id)
          report[:moved_discovery_rows] += Discovery.where(entity_user_id: profile.legacy_user_id)
            .update_all(entity_user_id: nil, company_profile_id: profile.id)
        end
        report
      end
    end

    def self.with_mappings(mappings, apply: false)
      raise Invalid, "Expected a list of mappings" unless mappings.is_a?(Array)
      report = nil
      Profile.transaction(requires_new: true) do
        Profile.connection.execute("SELECT pg_advisory_xact_lock(738439, 1)")
        mappings.each { |mapping| stage_profile!(mapping) }
        report = yield mappings.map { |mapping| mapping.fetch("legacy_user_id") }.uniq
        raise ActiveRecord::Rollback unless apply
      end
      report
    end
    private_class_method :with_mappings

    def self.interest_overlaps
      InterestIndication.issuer_level
        .joins("INNER JOIN svdex_company_profile_records AS profiles ON profiles.legacy_user_id = svdex_interest_indications.organization_id")
        .where(<<~SQL)
          EXISTS (
            SELECT 1 FROM svdex_interest_indications AS independent
            WHERE independent.company_profile_id = profiles.id
              AND independent.user_id = svdex_interest_indications.user_id
              AND independent.side = svdex_interest_indications.side
              AND NOT independent.listing_scoped
          )
        SQL
    end
    private_class_method :interest_overlaps

    def self.discovery_overlaps
      Discovery.where(superseded_by_id: nil)
        .joins("INNER JOIN svdex_company_profile_records AS profiles ON profiles.legacy_user_id = svdex_discoveries.entity_user_id")
        .where(<<~SQL)
          EXISTS (
            SELECT 1 FROM svdex_discoveries AS independent
            WHERE independent.company_profile_id = profiles.id
              AND independent.superseded_by_id IS NULL
          )
        SQL
    end
    private_class_method :discovery_overlaps

    def self.stage_profile!(mapping)
      unless mapping.is_a?(Hash) && mapping.keys.sort == %w[kind legacy_user_id name slug]
        raise Invalid, "Each mapping requires kind, legacy_user_id, name and slug"
      end
      id, kind, slug, name = mapping.values_at("legacy_user_id", "kind", "slug", "name")
      unless id.is_a?(Integer) && id.positive? && %w[companies funds people].include?(kind) &&
          slug.is_a?(String) && slug.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/) &&
          name.is_a?(String) && name.present? && name.length <= 120
        raise Invalid, "Invalid reviewed profile mapping"
      end
      account = User.lock.find_by(id: id)
      raise Invalid, "Legacy account #{id} does not exist" unless account

      profile = Profile.lock.find_by(legacy_user_id: id)
      if profile
        raise Invalid, "Conflicting mapping for legacy account #{id}" unless profile.kind == kind && profile.slug == slug
        return
      end

      profile = Profile.lock.find_by(kind: kind, slug: slug) || Profile.new(kind: kind, slug: slug, name: name)
      if profile.legacy_user_id || (profile.official_account_id && profile.official_account_id != id)
        raise Invalid, "Conflicting profile association for #{kind}/#{slug}"
      end
      if kind == "people" && (InterestIndication.exists?(organization_id: id) || OfferingBid.exists?(organization_id: id))
        raise Invalid, "Issuer account #{id} cannot be mapped to a person"
      end
      profile.update!(legacy_user_id: id)
    end
    private_class_method :stage_profile!
  end
end
