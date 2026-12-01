# frozen_string_literal: true

class PrepareSvdexIndependentProfiles < ActiveRecord::Migration[7.2]
  PROFILES = :svdex_company_profile_records

  def up
    # Adopt the existing localhost prototype tables when present. Hosted sites
    # get the same schema before any route or issuer binding changes.
    unless table_exists?(PROFILES)
      create_table PROFILES do |t|
        t.string :kind, default: "companies", null: false
        t.string :slug, null: false
        t.string :name, null: false
        t.text :summary
        t.boolean :listed, default: false, null: false
        t.references :official_account, index: false, foreign_key: { to_table: :users, on_delete: :nullify }
        t.references :logo_upload, index: false, foreign_key: { to_table: :uploads, on_delete: :nullify }
        t.jsonb :facts, default: {}, null: false
        t.string :catalog_key
        t.string :catalog_revision
        t.jsonb :catalog_document
        t.jsonb :catalog_snapshot
        t.timestamps null: false
      end
      add_check_constraint PROFILES, "kind IN ('companies','funds','people')", name: "svdex_profile_kind"
      add_index PROFILES, :catalog_key, unique: true
    end

    add_index PROFILES, %i[kind slug], unique: true, name: "svdex_profile_kind_slug"
    if index_exists?(PROFILES, :slug, unique: true)
      remove_index PROFILES, column: :slug, unique: true
    end

    # The legacy ID is provenance, independent from the optional login link.
    add_column PROFILES, :legacy_user_id, :bigint
    add_index PROFILES, :legacy_user_id, unique: true

    unless column_exists?(:svdex_interest_indications, :company_profile_id)
      add_reference :svdex_interest_indications, :company_profile, index: false,
        foreign_key: { to_table: PROFILES, on_delete: :restrict }
      change_column_null :svdex_interest_indications, :organization_id, true
      add_index :svdex_interest_indications, %i[user_id company_profile_id side], unique: true,
        where: "NOT listing_scoped", name: "svdex_interest_company_profile"
      add_check_constraint :svdex_interest_indications, "num_nonnulls(organization_id, company_profile_id) = 1",
        name: "svdex_interest_one_target"
    end

    unless column_exists?(:svdex_discoveries, :company_profile_id)
      add_reference :svdex_discoveries, :company_profile, index: false,
        foreign_key: { to_table: PROFILES, on_delete: :restrict }
      add_column :svdex_discoveries, :original_company_profile_id, :bigint
      change_column_null :svdex_discoveries, :original_entity_user_id, true
      add_index :svdex_discoveries, :company_profile_id, unique: true,
        where: "superseded_by_id IS NULL", name: "svdex_discovery_company_profile"
      add_check_constraint :svdex_discoveries, "num_nonnulls(original_entity_user_id, original_company_profile_id) = 1",
        name: "svdex_discovery_one_original_target"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Independent records must be preserved"
  end
end
