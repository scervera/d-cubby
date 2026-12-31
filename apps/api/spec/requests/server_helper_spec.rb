require "rails_helper"

RSpec.describe "Server helper API", type: :request do
  let(:owner) { create_user(role: "owner", password: "owner-password-1") }
  let(:folder) { Dir.mktmpdir("d-cubby-helper") }

  around do |example|
    with_env("SERVER_HELPER_PATH" => folder) { example.run }
  ensure
    FileUtils.rm_rf(folder)
  end

  before do
    allow(Dam).to receive(:feature_flags).and_return(Dam.feature_flags.merge(desktop_sync: true))
    beat
  end

  # The helper's heartbeat, as dcubby helper run writes it.
  def beat(at: Time.current)
    File.write(File.join(folder, "heartbeat"), "VERSION=0.13.5\nAT=#{at.utc.iso8601}\n")
  end

  def request_files = Dir.glob(File.join(folder, "requests", "*.req"))

  # What a request file holds, decoded.
  def request_values(file)
    File.readlines(file, chomp: true).to_h { |line| line.split("=", 2) }.transform_values { |v| Base64.strict_decode64(v) }
  end

  # The helper, having run a job.
  def finish(id, exit_code: 0, log: "done\n")
    dir = File.join(folder, "jobs", id)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "status"), "STATE=done\nCOMMAND=status\nEXIT=#{exit_code}\nSTARTED_AT=2026-12-31T10:00:00Z\nFINISHED_AT=2026-12-31T10:00:02Z\n")
    File.write(File.join(dir, "log"), log)
  end

  def post_job(body, user: owner)
    post "/api/v1/server_helper/jobs", params: body, headers: auth_headers(user), as: :json
  end

  it "is for the owner only" do
    get "/api/v1/server_helper", headers: auth_headers(create_user(role: "admin"))

    expect(response).to have_http_status(:forbidden)
  end

  it "is there only when the helper is set up and the server is licensed" do
    allow(Dam).to receive(:feature_flags).and_return(Dam.feature_flags.merge(desktop_sync: false))
    get "/api/v1/server_helper", headers: auth_headers(owner)
    expect(response).to have_http_status(:not_found)

    allow(Dam).to receive(:feature_flags).and_return(Dam.feature_flags.merge(desktop_sync: true))
    with_env("SERVER_HELPER_PATH" => nil) { get "/api/v1/server_helper", headers: auth_headers(owner) }
    expect(response).to have_http_status(:not_found)

    get "/api/v1/config"
    expect(json["features"]).to include("server_helper" => true)
  end

  it "says whether the helper is running, by its heartbeat" do
    get "/api/v1/server_helper", headers: auth_headers(owner)
    expect(json).to include("online" => true, "version" => "0.13.5", "jobs" => [])

    beat(at: 1.minute.ago)
    get "/api/v1/server_helper", headers: auth_headers(owner)
    expect(json["online"]).to be(false)
  end

  it "asks the helper for a command, and reads the job as the helper runs it" do
    post_job({ command: "backup_list", params: { offsite: true } })

    expect(response).to have_http_status(:accepted)
    id = json["id"]
    expect(json).to include("state" => "queued")
    expect(request_values(request_files.sole)).to eq("COMMAND" => "backup_list", "BY" => owner.email, "P_OFFSITE" => "true")
    expect(File.stat(request_files.sole).mode & 0o777).to eq(0o600)

    File.delete(request_files.sole)
    finish(id, log: "line one\nline two\n")
    get "/api/v1/server_helper/jobs/#{id}", headers: auth_headers(owner)
    expect(json).to include("state" => "done", "exit_code" => 0, "log" => "line one\nline two\n", "next_offset" => 18,
                            "output" => nil)

    File.write(File.join(folder, "jobs", id, "output"), %({"snapshots":[{"id":"20261231-120000"}]}\n))
    get "/api/v1/server_helper/jobs/#{id}", headers: auth_headers(owner)
    expect(json["output"]).to eq("snapshots" => [ { "id" => "20261231-120000" } ])

    get "/api/v1/server_helper/jobs/#{id}", params: { offset: 9 }, headers: auth_headers(owner)
    expect(json).to include("log" => "line two\n", "next_offset" => 18)

    # Read to the end: the next poll finds nothing new (and past the end, nothing either).
    [ 18, 500 ].each do |offset|
      get "/api/v1/server_helper/jobs/#{id}", params: { offset: offset }, headers: auth_headers(owner)
      expect(response).to have_http_status(:ok)
      expect(json).to include("log" => "", "next_offset" => 18)
    end

    get "/api/v1/server_helper", headers: auth_headers(owner)
    expect(json["jobs"].map { |j| j["id"] }).to eq([ id ])
  end

  it "needs the owner's password for anything that changes the server, and passes secrets only in the request" do
    body = { command: "restore", params: { backup_id: "20261213-020000", with_settings: true, migrate_storage: true },
             secrets: { restore_passphrase: "correct horse battery staple" } }

    post_job(body)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to eq("error" => "Enter your password to confirm.", "details" => { "password" => [ "is missing or wrong" ] })
    post_job(body.merge(password: "wrong"))
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("details", "password")).to be_present
    expect(request_files).to be_empty

    post_job(body.merge(password: "owner-password-1"))
    expect(response).to have_http_status(:accepted)
    expect(request_values(request_files.sole)).to include("COMMAND" => "restore", "P_BACKUP_ID" => "20261213-020000",
                                                          "P_WITH_SETTINGS" => "true", "P_MIGRATE_STORAGE" => "true",
                                                          "S_RESTORE_PASSPHRASE" => "correct horse battery staple")
    get "/api/v1/server_helper/jobs/#{json['id']}", headers: auth_headers(owner)
    expect(response.body).not_to include("correct horse")
  end

  it "refuses commands and values that aren't on the list" do
    [
      [ { command: "upgrade" }, /Unknown command/ ],
      [ { command: "backup_list", params: { folder: "/tmp" } }, /doesn't take folder/ ],
      [ { command: "backup_show", params: { backup_id: "../etc" } }, /isn't a backup/ ],
      [ { command: "backup_list", params: { from: "relative/path" } }, /full path/ ],
      [ { command: "backup_list", params: { from: "/srv/../etc" } }, /full path/ ],
      [ { command: "backup_list", params: { offsite: "yes" } }, /true or false/ ],
      [ { command: "backup_setup", params: { folder: "/srv/backups" }, secrets: { backup_passphrase: "short" } }, /12 characters/ ],
      [ { command: "storage_set", params: { provider: "ftp" } }, /local .* or s3/ ],
      [ { command: "storage_set", params: { provider: "s3", bucket: "b", endpoint: "ftp://x" } }, /https/ ],
      [ { command: "offsite_setup", params: { bucket: "b; rm -rf /" } }, /characters that aren't allowed/ ],
      [ { command: "backup_list", params: { from: { nested: 1 } } }, /flat values/ ]
    ].each do |body, message|
      post_job(body.merge(password: "owner-password-1"))
      expect(response).to have_http_status(:unprocessable_content), "#{body}: #{response.status}"
      expect(json["error"]).to match(message)
    end
    expect(request_files).to be_empty
  end

  it "never splits a character between two reads of a long log" do
    file = File.join(folder, "long.log")
    File.binwrite(file, ("a" * (ServerHelper::LOG_CHUNK - 1)) + "✓ done\n")
    first, offset = ServerHelper.send(:read_log, file, 0)
    rest, = ServerHelper.send(:read_log, file, offset)
    expect(offset).to eq(ServerHelper::LOG_CHUNK - 1)
    expect(first + rest).to eq(File.read(file))
  end

  it "says when the helper isn't running" do
    beat(at: 1.hour.ago)

    post_job({ command: "status" })

    expect(response).to have_http_status(:service_unavailable)
    expect(json["error"]).to include("dcubby helper on")
  end

  it "says when there's no such job" do
    get "/api/v1/server_helper/jobs/#{'a' * 24}", headers: auth_headers(owner)
    expect(response).to have_http_status(:not_found)
    get "/api/v1/server_helper/jobs/..%2Fheartbeat", headers: auth_headers(owner)
    expect(response).to have_http_status(:not_found)
  end
end
