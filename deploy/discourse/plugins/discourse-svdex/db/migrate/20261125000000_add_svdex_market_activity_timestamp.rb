# frozen_string_literal: true

class AddSvdexMarketActivityTimestamp < ActiveRecord::Migration[7.2]
  def change
    add_column :svdex_interest_indications, :market_activity_at, :datetime
  end
end
