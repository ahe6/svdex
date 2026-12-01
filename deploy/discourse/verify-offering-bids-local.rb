# frozen_string_literal: true
abort "Local only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"
Middleware::AnonymousCache.disable_anon_cache

def check_bid!(condition, message)
  raise message unless condition
  puts "PASS #{message}"
end

def bid_session(user = nil, password = nil)
  app = ActionDispatch::Integration::Session.new(Rails.application)
  app.host! "localhost"
  app.remote_addr = "198.18.#{SecureRandom.random_number(256)}.#{SecureRandom.random_number(254) + 1}"
  return [app, {}] unless user
  app.get "/session/csrf.json"
  headers = { "X-CSRF-Token" => app.response.parsed_body.fetch("csrf"), "HTTP_ACCEPT" => "application/json", "X-Requested-With" => "XMLHttpRequest" }
  app.post "/session.json", params: { login: user.username, password: password }, headers: headers
  raise "Login failed" unless app.response.status == 200
  [app, headers]
end
User.transaction do
  suffix = SecureRandom.hex(4)
  password = SecureRandom.hex(24)
  user = User.create!(username: "bidcheck_#{suffix}", email: "#{suffix}@example.invalid",
    password: password, active: true, approved: true, trust_level: 2)
  user.email_tokens.update_all(confirmed: true)
  member, headers = bid_session(user, password)
  %w[get put delete].each do |method|
    member.public_send(method, "/listings/offering-bids/1.json", headers: headers)
    check_bid!(member.response.status == 404, "the retired private bid #{method} endpoint is unavailable")
  end
  member.get "/listings/my-interest.json", headers: headers
  check_bid!(member.response.status == 404, "the legacy private history endpoint is unavailable")
  member.delete "/listings/my-interest/bid/1.json", headers: headers
  check_bid!(member.response.status == 404, "the old history withdrawal endpoint is unavailable")
  raise ActiveRecord::Rollback
end
