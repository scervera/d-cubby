require "rails_helper"

# Events are off unless EVENTS_ENABLED=true: their paths don't exist and the config says so.
RSpec.describe "Turning Events off", type: :request do
  let(:admin) { create_user(role: "admin") }

  around { |example| with_env("EVENTS_ENABLED" => nil) { example.run } }

  it "answers 404 for the reviewers' paths" do
    get "/api/v1/events", headers: auth_headers(admin)
    expect(response).to have_http_status(:not_found)

    post "/api/v1/events", params: { event: { name: "Spring Picnic" } }, headers: auth_headers(admin), as: :json
    expect(response).to have_http_status(:not_found)
    expect(Event.count).to eq(0)
  end

  it "answers 404 for the guests' paths" do
    event = organization.events.create!(name: "Spring Picnic", terms: "Be kind.", closes_at: 1.week.from_now,
                                        published_at: Time.current)

    get "/api/v1/guest/events/#{event.token}"
    expect(response).to have_http_status(:not_found)

    post "/api/v1/guest/events/#{event.token}/signups", params: { name: "Ada Guest", email: "ada@example.com" }, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it "tells the web app whether they're on" do
    get "/api/v1/config"
    expect(json.dig("features", "events")).to be(false)

    with_env("EVENTS_ENABLED" => "true") { get "/api/v1/config" }
    expect(json.dig("features", "events")).to be(true)
  end
end
