# frozen_string_literal: true
DiscourseSvdex::Engine.routes.draw do
  get "/discoveries/:username" => "discoveries#index", defaults: { format: :json }
  get "/discovery-credit/:user_id" => "discoveries#show", defaults: { format: :json }
  put "/discovery-credit/:user_id" => "discoveries#update", defaults: { format: :json }
  get "/interest-verifications/targets" => "interest_verifications#targets", defaults: { format: :json }
  get "/interest-verifications/users/:user_id" => "interest_verifications#index", defaults: { format: :json }
  post "/interest-verifications/users/:user_id" => "interest_verifications#create", defaults: { format: :json }
  delete "/interest-verifications/:id" => "interest_verifications#destroy", defaults: { format: :json }
  get "/market-topics/:target" => "market_topics#index", defaults: { format: :json }
  post "/market-topics/:target" => "market_topics#create", defaults: { format: :json }
  delete "/market-topics/:target/:id" => "market_topics#destroy", defaults: { format: :json }
  get "/interests/:organization_id" => "interests#index", defaults: { format: :json }
  put "/interests/:organization_id/:side" => "interests#update", defaults: { format: :json }
  delete "/interests/:organization_id/:side" => "interests#destroy", defaults: { format: :json }
  get "/event-locations" => "event_locations#index", defaults: { format: :json }
  get "/company-directory" => "company_directory#index", defaults: { format: :json }
  get "/company-profile/:username" => "company_directory#profile", defaults: { format: :json }
  get "/company-details/:user_id" => "company_details#show", defaults: { format: :json }
  put "/company-details/:user_id" => "company_details#update", defaults: { format: :json }
  get "/" => "listings#index"
  get ".json" => "listings#index"
  get "/companies" => "listings#companies", defaults: { format: :json }
  get "/previews" => "listings#previews", defaults: { format: :json }
  get "/watchlist" => "listings#saved"
  get "/:id" => "listings#show"
end
