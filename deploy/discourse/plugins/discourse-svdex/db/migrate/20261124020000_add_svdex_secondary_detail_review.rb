# frozen_string_literal: true

class AddSvdexSecondaryDetailReview < ActiveRecord::Migration[7.2]
  def change
    change_table :svdex_interest_indications do |t|
      t.datetime :detail_reviewed_at
      t.references :detail_reviewer, foreign_key: { to_table: :users, on_delete: :nullify }
    end
  end
end
