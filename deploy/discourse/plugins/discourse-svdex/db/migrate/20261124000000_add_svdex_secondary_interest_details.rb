# frozen_string_literal: true

class AddSvdexSecondaryInterestDetails < ActiveRecord::Migration[7.2]
  def change
    change_table :svdex_interest_indications do |t|
      t.string :instrument_type, limit: 32
      t.string :security_class, limit: 120
      t.string :round_reference, limit: 120
      t.datetime :detail_consent_at
    end
  end
end
