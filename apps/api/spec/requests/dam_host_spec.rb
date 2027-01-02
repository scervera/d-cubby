require "rails_helper"

# The dam gem mounted in D-cubby: its host contract, uploads and streaming.
RSpec.describe "DAM inside D-cubby", type: :request do
  let!(:owner) { create_user(role: "owner") }
  let(:editor) { create_user(role: "editor") }
  let(:viewer) { create_user(role: "viewer") }

  def upload(user, name: "sample.png", file: fixture_file_upload("sample.png", "image/png"))
    post "/api/v1/assets", params: { asset: { name: name, file: file } },
                           headers: auth_headers(user)
  end

  it "implements the user contract the gem expects" do
    expect(owner).to have_attributes(admin?: true, tenant_owner?: true, dam_writer?: true, tenant: organization)
    expect(editor).to have_attributes(admin?: false, tenant_owner?: false, dam_writer?: true)
    expect(viewer).to have_attributes(admin?: false, dam_writer?: false, disabled?: false)
    %i[assets collections smart_folders owned_groups owned_drop_zones subscribed_drop_zones].each do |assoc|
      expect(User.reflect_on_association(assoc)).to be_present
    end
  end

  it "lets editors upload into the organization and generates a thumbnail" do
    upload(editor)
    expect(response).to have_http_status(:created), response.body

    asset = Dam::Asset.sole
    expect(asset).to have_attributes(tenant_id: organization.id, user_id: editor.id)
    perform_enqueued_jobs(only: [ Dam::ThumbnailGenerationJob, Dam::AssetThumbnailJob ])
    expect(asset.reload.thumbnail).to be_attached
  end

  it "does not let viewers upload" do
    upload(viewer)
    expect(response).to have_http_status(:forbidden)
  end

  it "lists assets with URLs on the app's public address" do
    upload(editor)
    with_env("ACTIVE_STORAGE_HOST" => "https://dam.example.org") { get "/api/v1/assets", headers: auth_headers(viewer) }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("https://dam.example.org/rails/active_storage/")
  end

  it "streams with an Authorization header, never with a login token in the query string" do
    upload(editor)
    stream_path = "/api/v1/assets/#{Dam::Asset.sole.id}/stream"
    token = AuthToken.issue(viewer)

    get stream_path, headers: { "Authorization" => "Bearer #{token}" }
    expect(response).to have_http_status(:ok)
    get stream_path, params: { token: token }
    expect(response).to have_http_status(:unauthorized)

    AuthToken.revoke(token)
    get stream_path, headers: { "Authorization" => "Bearer #{token}" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "serves the stored file at the asset's file and download URLs" do
    upload(editor)
    get "/api/v1/assets/#{Dam::Asset.sole.id}", headers: auth_headers(viewer)
    asset_json = response.body

    %w[file_url download_url].each do |field|
      url = URI(asset_json[/"#{field}":"([^"]+)"/, 1] || raise("no #{field} in #{asset_json}"))
      get url.request_uri, headers: auth_headers(viewer)
      follow_redirect! while response.redirect?
      expect(response).to have_http_status(:ok), "#{field}: #{response.status}"
      expect(response.body.b).to eq(file_fixture("sample.png").binread)
    end
  end

  it "hands out stream URLs that stream one asset and stop working when the user is disabled", :disk_storage do
    upload(editor)
    different = StringIO.new(file_fixture("sample.png").binread + "other")
    upload(editor, name: "other.png", file: Rack::Test::UploadedFile.new(different, "image/png", true, original_filename: "other.png"))
    asset, other = Dam::Asset.order(:id).to_a
    token = AuthToken.issue(viewer)

    get "/api/v1/assets/#{asset.id}/stream_url", headers: { "Authorization" => "Bearer #{token}" }
    expect(response).to have_http_status(:ok)
    expect(json["expires_at"]).to be_present
    stream_url = URI(json["url"])
    # Disk storage can't presign, so it's the app's stream endpoint with a stream token.
    expect(stream_url.path).to eq("/api/v1/assets/#{asset.id}/stream")
    st = Rack::Utils.parse_query(stream_url.query).fetch("st")
    expect(json["url"]).not_to include(token)

    get stream_url.request_uri
    expect(response).to have_http_status(:ok)
    get "/api/v1/assets/#{other.id}/stream", params: { st: st }
    expect(response).to have_http_status(:unauthorized)

    # Revoking the login token doesn't cancel stream URLs already handed out (they expire
    # after Dam.config.stream_token_ttl); disabling the user does.
    AuthToken.revoke(token)
    get stream_url.request_uri
    expect(response).to have_http_status(:ok)
    viewer.disable!
    get stream_url.request_uri
    expect(response).to have_http_status(:unauthorized)
  end

  # With S3 storage a stream URL is a link signed by the bucket, which serves the file itself.
  it "hands out stream URLs signed by the bucket", :s3_storage do
    upload(editor)
    token = AuthToken.issue(viewer)

    get "/api/v1/assets/#{Dam::Asset.sole.id}/stream_url", headers: { "Authorization" => "Bearer #{token}" }
    expect(response).to have_http_status(:ok)
    url = URI(json["url"])
    expect(json["url"]).to start_with(ENV["S3_PUBLIC_ENDPOINT"].presence || ENV.fetch("S3_ENDPOINT"))
    expect(json["url"]).not_to include(token)

    answer = Net::HTTP.get_response(url)
    expect(answer).to be_a(Net::HTTPSuccess)
    expect(answer.body.b).to eq(file_fixture("sample.png").binread)
  end

  it "requires a login for stream URLs" do
    upload(editor)
    get "/api/v1/assets/#{Dam::Asset.sole.id}/stream_url"
    expect(response).to have_http_status(:unauthorized)
  end

  it "uses the organization's retention days for the recycle bin" do
    organization.update!(retention_days: 7)
    upload(editor)
    asset = Dam::Asset.sole

    freeze_time do
      delete "/api/v1/assets/#{asset.id}", headers: auth_headers(editor)
      expect(asset.reload.purge_after).to eq(7.days.from_now)
    end
  end

  it "reports dashboard stats" do
    upload(editor)
    get "/api/v1/dashboard/stats", headers: auth_headers(viewer)

    expect(json).to include("total_assets" => 1, "users" => 3)
    expect(json.dig("by_category", "image", "count")).to eq(1)
    expect(json["storage_bytes"]).to be > 0
  end

  it "keeps watched folders inside the configured roots and away from non-admins" do
    root = Dir.mktmpdir
    allow(Dam.config).to receive(:watched_folder_roots).and_return([ root ])
    params = { watched_folder: { name: "Inbox", scan_frequency_value: 5, scan_frequency_unit: "minutes",
                                 max_file_size_bytes: 10.megabytes } }

    post "/api/v1/watched_folders", params: params.deep_merge(watched_folder: { path: "/etc" }), headers: auth_headers(owner)
    expect(response).to have_http_status(:unprocessable_content)

    post "/api/v1/watched_folders", params: params.deep_merge(watched_folder: { path: root }), headers: auth_headers(editor)
    expect(response).to have_http_status(:forbidden)

    post "/api/v1/watched_folders", params: params.deep_merge(watched_folder: { path: root }), headers: auth_headers(owner)
    expect(response).to have_http_status(:created)
    expect(Dam::WatchedFolder.sole.tenant).to eq(organization)
  ensure
    FileUtils.rm_rf(root) if root
  end
end
