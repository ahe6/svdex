# frozen_string_literal: true
# These intentionally strict checks make an upstream upgrade require a review
# of the native implementation we extend, instead of silently trusting it.
abort "Local verification only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
require "json"
require "digest"
contracts = JSON.parse(File.read("/tmp/svdex-upstream-contracts.json"))
contracts.fetch("files").each do |entry|
  path = Rails.root.join(entry.fetch("path"))
  unless path.file? && Digest::SHA256.file(path).hexdigest == entry.fetch("sha256")
    raise "Upstream changed: #{entry.fetch('path')} (#{entry.fetch('integration')}). Review the integration and its tests before updating upstream-contracts.json."
  end
  puts "PASS reviewed upstream contract: #{entry.fetch('integration')}"
end
