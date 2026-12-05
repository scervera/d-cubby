require "rails_helper"

# The private dam-sync gem. Runs only when it is loaded:
#   BUNDLE_WITH=sync RAILS_GROUPS=sync bundle exec rspec
RSpec.describe "Desktop sync", type: :request, if: Gem.loaded_specs.key?("dam-sync") do
  let!(:owner) { create_user(role: "owner") }
  let(:viewer) { create_user(role: "viewer") }

  def pair(user, name: "Studio Mac")
    post "/api/v1/sync/devices", params: { name: name }, headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:created), response.body
    json
  end

  def device_headers(device) = { "Authorization" => "Bearer #{device["token"]}" }

  it "accepts a paired device's token until the device is revoked" do
    post "/api/v1/assets", params: { asset: { name: "sample.png", file: fixture_file_upload("sample.png", "image/png") } },
                           headers: auth_headers(owner)
    stream_path = "/api/v1/assets/#{Dam::Asset.sole.id}/stream"
    device = pair(viewer)

    get "/api/v1/assets", headers: device_headers(device)
    expect(response).to have_http_status(:ok)
    get stream_path, headers: device_headers(device)
    expect(response).to have_http_status(:ok)
    get stream_path, params: { token: device["token"] }
    expect(response).to have_http_status(:ok)

    delete "/api/v1/sync/devices/#{device["id"]}", headers: auth_headers(viewer)
    expect(response).to have_http_status(:no_content)

    get "/api/v1/assets", headers: device_headers(device)
    expect(response).to have_http_status(:unauthorized)
    get stream_path, headers: device_headers(device)
    expect(response).to have_http_status(:unauthorized)
    get stream_path, params: { token: device["token"] }
    expect(response).to have_http_status(:unauthorized)
  end

  it "signs out a user's devices when an admin resets their password" do
    device = pair(viewer)
    get "/api/v1/assets", headers: device_headers(device)
    expect(response).to have_http_status(:ok)

    post "/api/v1/users/#{viewer.id}/reset_password", headers: auth_headers(owner)
    expect(response).to have_http_status(:ok)

    get "/api/v1/assets", headers: device_headers(device)
    expect(response).to have_http_status(:unauthorized)
  end

  it "lists and revokes only the signed-in user's devices" do
    device = pair(viewer)

    get "/api/v1/sync/devices", headers: auth_headers(viewer)
    expect(json["devices"]).to match([ a_hash_including("id" => device["id"], "name" => "Studio Mac") ])

    get "/api/v1/sync/devices", headers: auth_headers(owner)
    expect(json["devices"]).to be_empty
    delete "/api/v1/sync/devices/#{device["id"]}", headers: auth_headers(owner)
    expect(response).to have_http_status(:not_found)
  end

  it "schedules the daily catch-up" do
    tasks = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml"))["production"]
    task = SolidQueue::RecurringTask.from_configuration("dam_sync_catch_up", **tasks["dam_sync_catch_up"].symbolize_keys)
    expect(task).to be_valid
  end
end
