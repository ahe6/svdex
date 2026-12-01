# frozen_string_literal: true

require "json"
require_relative "../lib/discourse_svdex/profile_cutover"

local = GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
staging = GlobalSetting.hostname == "staging.svdex.com" && SiteSetting.login_required &&
  !SiteSetting.allow_new_registrations && SiteSetting.disable_emails == "yes"
abort "Use the isolated local forum or closed staging" unless local || staging

apply = ENV["SVDEX_STAGE_PROFILE_LINKS"] == "1"
rehearse = ENV["SVDEX_REHEARSE_PROFILE_REFERENCES"] == "1"
abort "Use either rehearsal or identity-link apply" if rehearse && apply

mappings = JSON.parse($stdin.read)
if rehearse
  result = DiscourseSvdex::ProfileCutover.rehearse!(mappings)
  puts JSON.generate(result.merge(rolled_back: true))
else
  result = DiscourseSvdex::ProfileCutover.stage!(mappings, apply: apply)
  puts JSON.generate(result.merge(applied: apply))
end
