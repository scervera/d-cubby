require "rails_helper"

RSpec.describe "WebDAV drop folders", type: :request do
  let!(:owner) { create_user(role: "owner") }
  let(:editor) { create_user(role: "editor") }
  let(:app_password) { editor.app_passwords.create!(name: "Finder").password }
  let(:drop_root) { Dir.mktmpdir }
  let!(:folder) do
    Dam::WatchedFolder.create!(tenant: organization, name: "Studio Inbox", path: Dir.mktmpdir, scan_frequency_value: 5,
                               scan_frequency_unit: "minutes", max_file_size_bytes: 100.megabytes)
                      .tap { |f| f.update_column(:network_drops, true) }
  end

  before do
    allow(Dam.config).to receive(:drop_root).and_return(drop_root)
    NetworkDrops.cache = ActiveSupport::Cache::MemoryStore.new
  end

  after do
    NetworkDrops.cache = nil
    FileUtils.rm_rf(drop_root)
  end

  def basic(email, password) = ActionController::HttpAuthentication::Basic.encode_credentials(email, password)

  def dav(method, path, user: editor, password: app_password, headers: {})
    headers = { "X-Forwarded-Method" => method, "X-Forwarded-Uri" => path }.merge(headers)
    headers["Authorization"] = basic(user.email, password) if user
    get "/api/v1/dav/authorize", headers: headers
  end

  describe "authorize" do
    it "serves a writer their own directory of the folder's drop area" do
      dav("PROPFIND", "/dav/studio-inbox/")

      expect(response).to have_http_status(:ok)
      user_dir = File.join(drop_root, folder.id.to_s, editor.id.to_s)
      expect(response.headers["X-Dcubby-Dav-Root"]).to eq(user_dir)
      expect(response.headers["X-Dcubby-Dav-Prefix"]).to eq("/dav/studio-inbox")
      expect(Dir.exist?(user_dir)).to be(true)
    end

    it "asks for credentials, without counting it as a failure" do
      folder
      dav("PROPFIND", "/dav/studio-inbox/", user: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["WWW-Authenticate"]).to start_with('Basic realm="D-cubby"')
      expect(Dam::WatchFolderNotification.count).to eq(0)
    end

    it "refuses a wrong password, the account password and a revoked app password, and notes it once" do
      folder
      dav("PROPFIND", "/dav/studio-inbox/", password: "dcubby_app_wrong")
      expect(response).to have_http_status(:unauthorized)
      dav("PROPFIND", "/dav/studio-inbox/", password: DCubbySpecHelpers::PASSWORD)
      expect(response).to have_http_status(:unauthorized)

      editor.app_passwords.find_by!(token_digest: AppPassword.digest(app_password)).revoke!
      dav("PROPFIND", "/dav/studio-inbox/")
      expect(response).to have_http_status(:unauthorized)

      refusals = Dam::WatchFolderNotification.where(watched_folder: folder, type: "drop_refused")
      expect(refusals.count).to eq(1)
      expect(refusals.first.metadata).to include("email" => editor.email, "ip" => "127.0.0.1")
    end

    it "refuses disabled users" do
      password = app_password
      editor.update_column(:disabled_at, Time.current) # skips the callback that revokes app passwords
      dav("PROPFIND", "/dav/studio-inbox/", password: password)

      expect(response).to have_http_status(:unauthorized)
    end

    it "refuses viewers and people outside the folder's groups" do
      viewer = create_user(role: "viewer")
      dav("PROPFIND", "/dav/studio-inbox/", user: viewer, password: viewer.app_passwords.create!(name: "x").password)
      expect(response).to have_http_status(:forbidden)

      group = Dam::Group.create!(tenant: organization, owner: owner, name: "Photographers")
      folder.update_columns(drop_access: "groups", drop_group_ids: [ group.id ])
      dav("PROPFIND", "/dav/studio-inbox/")
      expect(response).to have_http_status(:forbidden)

      group.add_member(editor)
      dav("PROPFIND", "/dav/studio-inbox/")
      expect(response).to have_http_status(:ok)
      expect(Dam::WatchFolderNotification.where(type: "drop_refused").count).to eq(2)
    end

    it "refuses folders with drops off, and unknown folders, only after sign-in" do
      folder.update_column(:network_drops, false)
      dav("PROPFIND", "/dav/studio-inbox/")
      expect(response).to have_http_status(:forbidden)

      dav("PROPFIND", "/dav/nope/", user: nil)
      expect(response).to have_http_status(:unauthorized)
      dav("PROPFIND", "/dav/nope/")
      expect(response).to have_http_status(:not_found)
    end

    it "allows the WebDAV methods clients need and nothing else" do
      folder
      %w[OPTIONS PROPFIND PROPPATCH MKCOL LOCK UNLOCK DELETE PUT].each do |method|
        dav(method, "/dav/studio-inbox/a.png")
        expect(response).to have_http_status(:ok), method
      end

      dav("POST", "/dav/studio-inbox/a.png")
      expect(response).to have_http_status(:method_not_allowed)
      expect(response.headers["Allow"]).to include("PROPFIND", "PUT", "LOCK")
    end

    it "keeps MOVE and COPY inside the same folder" do
      folder
      dav("MOVE", "/dav/studio-inbox/a.png", headers: { "Destination" => "https://dam.example/dav/studio-inbox/b.png" })
      expect(response).to have_http_status(:ok)

      dav("MOVE", "/dav/studio-inbox/a.png", headers: { "Destination" => "https://dam.example/dav/other/b.png" })
      expect(response).to have_http_status(:forbidden)
      dav("COPY", "/dav/studio-inbox/a.png", headers: { "Destination" => "https://dam.example/dav/studio-inbox/../x/b.png" })
      expect(response).to have_http_status(:ok) # the dav service resolves the path inside the user's root
    end

    it "refuses uploads over the folder's limit, or that would nearly fill the disk" do
      folder
      dav("PUT", "/dav/studio-inbox/big.mov", headers: { "X-Dcubby-Content-Length" => 101.megabytes.to_s })
      expect(response).to have_http_status(:content_too_large)

      # Finder's chunked uploads: the real total, whatever Content-Length says.
      dav("PUT", "/dav/studio-inbox/big.mov", headers: { "X-Expected-Entity-Length" => 101.megabytes.to_s,
                                                          "X-Dcubby-Content-Length" => "100" })
      expect(response).to have_http_status(:content_too_large)

      allow(NetworkDrops).to receive(:free_bytes).and_return(2.gigabytes + 10.megabytes)
      dav("PUT", "/dav/studio-inbox/clip.mov", headers: { "X-Dcubby-Content-Length" => 50.megabytes.to_s })
      expect(response).to have_http_status(:insufficient_storage)
    end

    it "records uploads, but not clutter or the empty file clients create first" do
      folder
      dav("PUT", "/dav/studio-inbox/Shoot/clip%201.mov", headers: { "X-Dcubby-Content-Length" => "1234" })
      dav("PUT", "/dav/studio-inbox/._clip%201.mov", headers: { "X-Dcubby-Content-Length" => "4096" })
      dav("PUT", "/dav/studio-inbox/empty.mov", headers: { "X-Dcubby-Content-Length" => "0" })
      dav("PUT", "/dav/studio-inbox/Shoot/clip%201.mov", headers: { "X-Dcubby-Content-Length" => "1234" }) # a retry

      drops = Dam::WatchFolderNotification.where(watched_folder: folder, type: "file_dropped")
      expect(drops.count).to eq(1)
      expect(drops.first).to have_attributes(file_path: "clip 1.mov")
      expect(drops.first.metadata).to include("size" => 1234, "ip" => "127.0.0.1",
                                              "dropped_by" => include("id" => editor.id))
    end

    it "records a document that is a folder once, by its own name" do
      %w[Index.zip preview.jpg Data/photo.png].each do |name|
        dav("PUT", "/dav/studio-inbox/Work/Letter.pages/#{name}", headers: { "X-Dcubby-Content-Length" => "1000" })
      end

      expect(Dam::WatchFolderNotification.where(type: "file_dropped").sole.message).to start_with("Letter.pages was dropped")
    end

    it "blocks an address after repeated failures, even with the right password" do
      folder
      20.times { dav("PROPFIND", "/dav/studio-inbox/", user: create_user, password: "dcubby_app_wrong") }

      dav("PROPFIND", "/dav/studio-inbox/")
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers["Retry-After"]).to eq("300")
    end

    it "blocks an account after repeated failures, from any address" do
      folder
      10.times do |i|
        dav("PROPFIND", "/dav/studio-inbox/", password: "dcubby_app_wrong", headers: { "REMOTE_ADDR" => "10.0.0.#{i + 1}" })
      end

      dav("PROPFIND", "/dav/studio-inbox/", headers: { "REMOTE_ADDR" => "10.0.0.99" })
      expect(response).to have_http_status(:too_many_requests)
    end
  end

  describe "root" do
    it "lists only the folders the user may drop into" do
      folder
      Dam::WatchedFolder.create!(tenant: organization, name: "Archive", path: Dir.mktmpdir, scan_frequency_value: 5,
                                 scan_frequency_unit: "minutes", max_file_size_bytes: 1.megabyte)

      get "/api/v1/dav/root", headers: { "X-Forwarded-Method" => "PROPFIND", "Depth" => "1",
                                         "Authorization" => basic(editor.email, app_password) }

      expect(response).to have_http_status(:multi_status)
      hrefs = Nokogiri::XML(response.body).xpath("//D:href", "D" => "DAV:").map(&:text)
      expect(hrefs).to eq([ "/dav/", "/dav/studio-inbox/" ])
    end

    it "answers OPTIONS without signing in, as a class 2 server" do
      get "/api/v1/dav/root", headers: { "X-Forwarded-Method" => "OPTIONS" }

      expect(response).to have_http_status(:ok)
      expect(response.headers["DAV"]).to eq("1, 2")
    end

    it "needs a sign-in to list, and refuses writes" do
      get "/api/v1/dav/root", headers: { "X-Forwarded-Method" => "PROPFIND" }
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/dav/root", headers: { "X-Forwarded-Method" => "PUT", "Authorization" => basic(editor.email, app_password) }
      expect(response).to have_http_status(:method_not_allowed)
    end
  end
end
