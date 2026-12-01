# frozen_string_literal: true
require_relative "public_catalog_document"
module DiscourseSvdex
  module Prototypes
    module PublicCatalog
      extend self
      Invalid = CatalogDocument::Invalid
      SECURITY_STATE = "svdex_public_catalog"
      def ready?
        defined?(CompanyProfileRecord) && CompanyProfileRecord.table_exists? && CompanyProfileRecord.column_names.include?("catalog_snapshot")
      end
      def ready!
        raise Invalid, "Independent profile backend must be installed before content sync" unless ready?
      end
      def import!(bundle, actor:, apply: false)
        ready!
        raise Discourse::InvalidAccess unless actor&.active? && actor.staff?
        PublicCatalogDocument.validate_bundle!(bundle)
        reports = []
        CompanyProfileRecord.transaction(requires_new: true) do
          # All content imports serialize, including separate processes.
          ActiveRecord::Base.connection.execute("SELECT pg_advisory_xact_lock(738439, 1)")
          bundle.fetch("entries").sort_by { |e| [e["kind"], e["document"]["id"]] }.each do |entry|
            kind, doc = entry.values_at("kind", "document")
            result = case kind
            when "securities" then security!(doc, actor, dry_run: !apply)
            else profile!(kind, doc, actor)
            end
            reports << { kind: kind, id: doc["id"], changed: result }
          end
          raise ActiveRecord::Rollback unless apply
        end
        reports
      end
      def tag!(name, group_name)
        return nil unless name
        tag = Tag.find_by(name: name)
        if tag && !DiscourseTagging.visible_tags(Guardian.new).where(id: tag.id).exists?
          raise Invalid, "Content cannot claim a restricted tag"
        end
        tag ||= Tag.create!(name: name)
        group = TagGroup.find_by_name_insensitive(group_name) || TagGroup.create!(name: group_name)
        group.tags << tag unless group.tags.exists?(tag.id)
        raise Invalid, "Content tags must be public" unless DiscourseTagging.visible_tags(Guardian.new).where(id: tag.id).exists?
        tag
      end
      def profile!(kind, doc, actor)
        legacy = kind == "companies"
        tag = tag!(legacy ? doc["company_tag"] : doc["tag"], kind == "people" ? "People" : "Companies")
        sector = tag!(doc["sector"], "Sectors")
        values = if legacy
          CompanyCatalog.attributes(doc, Guardian.new(actor))
        else
          facts = PublicCatalogDocument::FIELDS.fetch(kind).to_h { |key| [key, doc["facts"][key]] }
          if kind == "people"
            facts.merge!("location" => doc["location"], "topic_tag_id" => tag&.id)
            if facts["net_worth"] && PeopleDirectory.estimate(facts).nil?
              raise Invalid, "Invalid sourced net-worth estimate"
            end
          else
            facts.merge!("headquarters_country" => doc["location"], "company_tag_id" => tag&.id, "sector_tag_id" => sector&.id)
            managers = Array(facts["manager_companies"])
            unless CompanyProfileRecord.where(kind: "companies", slug: managers).count == managers.length
              raise Invalid, "A fund manager must match a company catalog ID"
            end
            facts.each { |key, value| CompanyDirectory.validate!(key, value) unless %w[sector_tag_id company_tag_id manager_companies].include?(key) }
          end
          { "name" => doc["name"], "summary" => doc["summary"], "facts" => facts }
        end
        key = legacy ? doc["id"] : "#{kind}/#{doc['id']}"
        record = CompanyProfileRecord.find_by(catalog_key: key) || CompanyProfileRecord.find_by(slug: doc["id"], kind: kind) || CompanyProfileRecord.new(slug: doc["id"], kind: kind, listed: true)
        record.with_lock do
          raise Invalid, "Profile identity collision" unless record.kind == kind && (!record.catalog_key || record.catalog_key == key)
          snapshot = legacy ? CompanyCatalog.snapshot(record) : profile_snapshot(record, values["facts"].keys)
          raise Invalid, "Database edits conflict with reviewed content: #{key}" if record.catalog_key && snapshot != record.catalog_snapshot
          revision = CatalogDocument.revision(doc)
          return false if record.catalog_revision == revision
          record.assign_attributes(name: values["name"], summary: values["summary"], facts: record.facts.merge(values["facts"]), catalog_key: key, catalog_revision: revision, catalog_document: doc, catalog_snapshot: values)
          record.save!
          StaffActionLogger.new(actor).log_custom("svdex_public_catalog_import", kind: kind, profile_id: record.id, revision: revision)
        end
        true
      end
      def profile_snapshot(record, keys)
        { "name" => record.name, "summary" => record.summary, "facts" => record.facts.slice(*keys) }
      end
      def security!(doc, actor, dry_run: false)
        category = SecuritiesDirectory.public_category
        raise Invalid, "The public offerings category is unavailable" unless category

        facts = doc.fetch("facts")
        key = SecuritiesDirectory::CATALOG_KEY
        link = TopicCustomField.find_by(name: key, value: doc.fetch("id"))
        topic = link ? Topic.with_deleted.find_by(id: link.topic_id) : Topic.find_by(id: facts["topic_id"])
        raise Invalid, "Use the existing public security topic ID" unless topic && topic.id == facts["topic_id"]

        fields = ["instrument_type", *PublicCatalogDocument::SECURITY_TERMS].to_h do |field|
          custom_key = "svdex_#{field}"
          value = facts[field]
          [custom_key, value.nil? ? nil : DiscourseSvdex.validate_field!(custom_key, value)]
        end
        fields["svdex_summary"] = DiscourseSvdex.validate_field!("svdex_summary", doc["summary"])
        raw = [doc["summary"], facts["description"]].join("\n\n")
        issuer_id = CompanyCatalog.tag_id(doc["tag"], "Companies", Guardian.new)
        sector_id = CompanyCatalog.tag_id(doc["sector"], "Sectors", Guardian.new)
        catalog_tags = Tag.where(id: [issuer_id, sector_id].compact).pluck(:name)
        revision = CatalogDocument.revision(doc)
        values = { title: doc["name"], raw: raw, tags: catalog_tags }

        topic.lock!
        raise Invalid, "Only visible public securities can be managed here" unless SecuritiesDirectory.eligible?(topic, category)
        current_key = topic.custom_fields[key]
        raise Invalid, "This security topic belongs to another directory file" if current_key && current_key != doc["id"]
        state = topic.custom_fields[SECURITY_STATE]
        if current_key
          raise Invalid, "Security content ownership is missing" unless state.is_a?(Hash)
          raise Invalid, "Database edits conflict with reviewed security content" unless state["snapshot"] == security_snapshot(topic, state["tags"])
          return false if state["revision"] == revision && fields.all? { |field, value| topic.custom_fields[field] == value }
        end
        # Keep operational tags, including any staff-managed exemption tags.
        existing_tags = topic.tags.pluck(:name)
        untouched_tags = existing_tags - Array(state&.fetch("tags", nil))
        values[:tags] = (untouched_tags + catalog_tags).uniq
        return true if dry_run
        first_post = topic.first_post
        if topic.title != values[:title] || first_post.raw != raw || existing_tags.sort != values[:tags].sort
          raise Invalid, "Native security revision failed" unless PostRevisor.new(first_post).revise!(actor, values, skip_validations: true, bypass_bump: true)
        end

        topic.reload
        topic.custom_fields.merge!(fields, key => doc["id"])
        topic.custom_fields[SECURITY_STATE] = { "revision" => revision, "tags" => catalog_tags, "snapshot" => security_snapshot(topic, catalog_tags) }
        topic.save_custom_fields
        StaffActionLogger.new(actor).log_custom("svdex_security_catalog_import", topic_id: topic.id, revision: revision)
        true
      end

      def security_snapshot(topic, catalog_tags)
        { "name" => topic.title, "raw" => topic.first_post.raw,
          "tags" => (topic.tags.pluck(:name) & Array(catalog_tags)).sort,
          "fields" => DiscourseSvdex::FIELDS.keys.to_h { |field| [field, topic.custom_fields[field]] } }
      end
    end
  end
end
