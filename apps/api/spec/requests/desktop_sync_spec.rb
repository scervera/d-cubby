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

  # A license signed by a throwaway key that stands in for ours. The real public keys ship
  # in dam-sync; the private key never comes near this repo.
  let(:signing_key) { OpenSSL::PKey.generate_key("ED25519") }

  def license_key(max_devices: nil)
    DamSync::License.issue(customer: "Test Studio", expires_on: Date.current + 1.year,
                           max_devices: max_devices, private_key: signing_key)
  end

  around do |example|
    DamSync::License.public_keys = [ signing_key ]
    DamSync.license_key = license_key
    example.run
  ensure
    DamSync.license_key = nil
    DamSync::License.public_keys = nil # back to the keys that ship in the gem
  end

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
    expect(response).to have_http_status(:unauthorized)
    get "#{stream_path}_url", headers: device_headers(device)
    expect(response).to have_http_status(:ok)
    get URI(json["url"]).request_uri
    expect(response).to have_http_status(:ok)

    delete "/api/v1/sync/devices/#{device["id"]}", headers: auth_headers(viewer)
    expect(response).to have_http_status(:no_content)

    get "/api/v1/assets", headers: device_headers(device)
    expect(response).to have_http_status(:unauthorized)
    get stream_path, headers: device_headers(device)
    expect(response).to have_http_status(:unauthorized)
    get "#{stream_path}_url", headers: device_headers(device)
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

  it "lists a document again when it's checked out and when it has a new version" do
    document = Dam::Asset.new(name: "notes.txt", tenant: organization, user: owner)
    document.file.attach(io: StringIO.new("first"), filename: "notes.txt", content_type: "text/plain")
    document.save!
    device = device_headers(pair(viewer))
    get "/api/v1/sync/changes", headers: device
    cursor = json["cursor"]

    post "/api/v1/assets/#{document.id}/check_out", headers: auth_headers(owner)
    get "/api/v1/sync/changes", params: { cursor: cursor }, headers: device
    expect(json["changes"].sole["data"]).to include("version" => 1, "checked_out_by" => a_hash_including("id" => owner.id, "name" => owner.name))

    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("second"), filename: "notes.txt", content_type: "text/plain")
    Dam::DocumentVersions.check_in(Dam::Asset.find(document.id), blob, user: owner, filename: "notes.txt")
    get "/api/v1/sync/changes", params: { cursor: cursor }, headers: device
    expect(json["changes"].sole["data"]).to include("version" => 2, "checked_out_by" => nil, "checksum" => Digest::MD5.base64digest("second"))
  end

  context "without a license" do
    before { DamSync.license_key = nil }

    it "refuses sync with a reason the Mac app shows, but keeps devices manageable" do
      post "/api/v1/sync/devices", params: { name: "Studio Mac" }, headers: auth_headers(viewer), as: :json
      expect(response).to have_http_status(:forbidden)
      expect(json["error"]).to eq("Desktop sync is not licensed on this server: no license key is set.")

      get "/api/v1/sync/devices", headers: auth_headers(viewer)
      expect(response).to have_http_status(:ok)
    end

    it "still reports desktop sync in /config, so the Mac app tries to pair and shows that reason" do
      get "/api/v1/config"
      expect(json["features"]).to include("desktop_sync" => true)
    end
  end

  it "refuses to pair past the license's device limit" do
    DamSync.license_key = license_key(max_devices: 1)
    pair(viewer)

    post "/api/v1/sync/devices", params: { name: "Second Mac" }, headers: auth_headers(owner), as: :json
    expect(response).to have_http_status(:forbidden)
    expect(json["error"]).to start_with("This server's license allows 1 devices")
  end

  it "never sends the license key to clients" do
    key = DamSync.license_key
    get "/api/v1/config"
    expect(response.body).not_to include(key)
    get "/api/v1/system/status", headers: auth_headers(owner)
    expect(response.body).not_to include(key)
  end

  it "schedules the daily catch-up" do
    tasks = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml"))["production"]
    task = SolidQueue::RecurringTask.from_configuration("dam_sync_catch_up", **tasks["dam_sync_catch_up"].symbolize_keys)
    expect(task).to be_valid
  end
end
