require "rails_helper"

RSpec.describe "Backups API", type: :request do
  let(:owner) { create_user(role: "owner") }
  let(:root) { Dir.mktmpdir("d-cubby-backups") }

  around do |example|
    with_env("BACKUP_PATH" => root, "BACKUP_PASSPHRASE" => "correct horse battery staple", "BACKUP_HOST_PATH" => "/srv/backups") { example.run }
  ensure
    FileUtils.rm_rf(root)
  end

  it "is for admins only" do
    get "/api/v1/backups", headers: auth_headers(create_user(role: "editor"))

    expect(response).to have_http_status(:forbidden)
  end

  it "shows the status, schedule and history, never the passphrase" do
    organization.update!(backup_hour: 3, backup_keep: 7)
    BackupRun.create!(trigger: "scheduled", status: "succeeded", started_at: 1.day.ago, finished_at: 1.day.ago + 1.minute, snapshot_id: "20261213-030000")
    BackupRun.create!(trigger: "manual", status: "failed", started_at: 1.hour.ago, finished_at: 1.hour.ago, error: "disk full", requested_by: owner)

    get "/api/v1/backups", headers: auth_headers(owner)

    expect(json).to include("configured" => true, "folder" => "/srv/backups", "passphrase_set" => true, "running" => false,
                            "schedule" => { "hour" => 3, "keep" => 7 }, "snapshots" => [], "folder_error" => nil)
    expect(json["next_run_at"]).to be_present
    expect(json["last_success"]["snapshot_id"]).to eq("20261213-030000")
    expect(json["runs"].map { |r| r["status"] }).to eq(%w[failed succeeded])
    expect(json["runs"].first).to include("error" => "disk full", "requested_by" => owner.name)
    expect(response.body).not_to include("correct horse")
  end

  it "says when backups aren't set up" do
    with_env("BACKUP_PATH" => nil) do
      get "/api/v1/backups", headers: auth_headers(owner)
      expect(json).to include("configured" => false, "next_run_at" => nil)

      post "/api/v1/backups", headers: auth_headers(owner)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to include("dcubby backup setup")
    end
  end

  it "starts a backup in the background and shows it as running" do
    expect { post "/api/v1/backups", headers: auth_headers(owner) }.to have_enqueued_job(BackupJob)

    expect(response).to have_http_status(:accepted)
    expect(json["running"]).to be(true)
    expect(BackupRun.last).to have_attributes(trigger: "manual", status: "running", requested_by: owner)
  end

  it "won't start a second backup while one runs" do
    BackupRun.create!(trigger: "scheduled", started_at: 5.minutes.ago)

    post "/api/v1/backups", headers: auth_headers(owner)

    expect(response).to have_http_status(:conflict)
  end

  it "ignores a run that has been 'running' for too long (its worker stopped)" do
    BackupRun.create!(trigger: "scheduled", started_at: 13.hours.ago)

    post "/api/v1/backups", headers: auth_headers(owner)

    expect(response).to have_http_status(:accepted)
  end

  it "changes the schedule and the number of backups kept" do
    patch "/api/v1/backups/schedule", params: { schedule: { hour: 4, keep: 30 } }, headers: auth_headers(owner), as: :json
    expect(json["schedule"]).to eq("hour" => 4, "keep" => 30)

    patch "/api/v1/backups/schedule", params: { schedule: { hour: nil } }, headers: auth_headers(owner), as: :json
    expect(json["schedule"]).to eq("hour" => nil, "keep" => 30)
    expect(json["next_run_at"]).to be_nil

    patch "/api/v1/backups/schedule", params: { schedule: { hour: 24, keep: 0 } }, headers: auth_headers(owner), as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "lists the backups in the folder" do
    dir = File.join(root, "snapshots", "20261213-020000")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "manifest.json"), { format: "d-cubby-backup", version: 1, created_at: "2026-12-13T02:00:00Z",
                                                  app_version: "0.9.0", counts: { assets: 3 }, files: { count: 5, bytes: 1000 },
                                                  database: { bytes: 24 } }.to_json)

    get "/api/v1/backups", headers: auth_headers(owner)

    expect(json["snapshots"]).to eq([ { "id" => "20261213-020000", "created_at" => "2026-12-13T02:00:00Z", "app_version" => "0.9.0",
                                        "assets" => 3, "files" => 5, "bytes" => 1024 } ])
  end

  it "shows the backup folder on System status" do
    get "/api/v1/system/status", headers: auth_headers(owner)

    expect(json.dig("integrations", "backups")).to eq("configured" => true, "folder" => "/srv/backups")
  end
end
