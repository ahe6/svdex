# frozen_string_literal: true
abort "Local verification only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
require_relative "svdex-production-smoke"

before = { backup_with_uploads: SiteSetting.backup_with_uploads, backup_frequency: SiteSetting.backup_frequency }
begin
  SiteSetting.backup_with_uploads = true
  SiteSetting.backup_frequency = 1
  SvdexProductionSmoke.run!(hostname: GlobalSetting.hostname, owner: User.find_by!(username: "svdex"))
ensure
  before.each { |key, value| SiteSetting.public_send("#{key}=", value) }
end
