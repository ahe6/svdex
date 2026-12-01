# frozen_string_literal: true

class ScopeSvdexInterestToListings < ActiveRecord::Migration[7.2]
  def up
    add_column :svdex_interest_indications, :listing_scoped, :boolean, default: false, null: false
    change_issuer_index(:organization_id, "svdex_interest_canonical", scoped: true)
    if index_name_exists?(:svdex_interest_indications, "svdex_interest_company_profile")
      change_issuer_index(:company_profile_id, "svdex_interest_company_profile", scoped: true)
    end
    add_index :svdex_interest_indications, [:topic_id, :user_id, :side], unique: true,
      where: "listing_scoped AND topic_id IS NOT NULL", name: "svdex_interest_listing"
  end

  def down
    # Listing-scoped records cannot be folded into issuer records without losing
    # their consent and scope. Preserve them rather than silently merging them.
    if select_value("SELECT EXISTS(SELECT 1 FROM svdex_interest_indications WHERE listing_scoped)")
      raise ActiveRecord::IrreversibleMigration, "Listing-scoped interest records exist"
    end
    remove_index :svdex_interest_indications, name: "svdex_interest_listing"
    change_issuer_index(:organization_id, "svdex_interest_canonical", scoped: false)
    if index_name_exists?(:svdex_interest_indications, "svdex_interest_company_profile")
      change_issuer_index(:company_profile_id, "svdex_interest_company_profile", scoped: false)
    end
    remove_column :svdex_interest_indications, :listing_scoped
  end

  private

  def change_issuer_index(column, name, scoped:)
    remove_index :svdex_interest_indications, name: name
    add_index :svdex_interest_indications, [:user_id, column, :side], unique: true,
      where: scoped ? "NOT listing_scoped" : nil, name: name
  end
end
