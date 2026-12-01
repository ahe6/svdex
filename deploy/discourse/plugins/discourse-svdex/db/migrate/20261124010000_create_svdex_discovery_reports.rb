# frozen_string_literal: true

class CreateSvdexDiscoveryReports < ActiveRecord::Migration[7.2]
  def change
    create_table :svdex_discovery_windows do |t|
      t.string :target_key, null: false
      t.datetime :cutoff_at, null: false
      t.integer :carry_pool_bps
      t.timestamps null: false
    end
    add_index :svdex_discovery_windows, :target_key, unique: true
    add_check_constraint :svdex_discovery_windows, "carry_pool_bps BETWEEN 0 AND 10000", name: "svdex_discovery_carry_cap"

    create_table :svdex_discovery_reports do |t|
      t.references :user, foreign_key: { on_delete: :nullify }
      t.references :window, foreign_key: { to_table: :svdex_discovery_windows }
      t.string :reference, null: false
      t.string :kind, null: false
      t.string :target_key
      t.string :issuer_key
      t.string :name, null: false
      t.string :issuer_name
      t.string :security_class
      t.string :round_name
      t.string :source_url
      t.text :description, null: false
      t.string :status, null: false, default: "submitted"
      t.jsonb :review_events, null: false, default: []
      t.timestamps null: false
    end
    add_index :svdex_discovery_reports, :reference, unique: true
    add_index :svdex_discovery_reports, [:window_id, :user_id], unique: true, where: "status = 'accepted'",
      name: "svdex_discovery_one_credit_per_contributor"
  end
end
