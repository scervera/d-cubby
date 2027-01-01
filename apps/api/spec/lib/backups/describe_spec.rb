require "rails_helper"

RSpec.describe Backups::Describe do
  let(:r2) do
    { "STORAGE_PROVIDER" => "s3", "S3_ENDPOINT" => "https://acct.r2.cloudflarestorage.com", "S3_BUCKET" => "media",
      "S3_ACCESS_KEY_ID" => "key-id", "S3_SECRET_ACCESS_KEY" => "very-secret" }
  end
  let(:disk) { { "STORAGE_PROVIDER" => "local", "STORAGE_HOST_PATH" => "/srv/files" } }
  let(:snapshot) do
    Backups::Catalog::Snapshot.new("20261213-020000", nil, {
      "created_at" => "2026-12-13T02:00:00Z", "app_version" => "0.13.0", "storage_provider" => "s3",
      "counts" => { "assets" => 3 }, "files" => { "count" => 5, "bytes" => 100 }, "database" => { "bytes" => 20 }
    })
  end

  describe ".storage" do
    it "describes a bucket by its name and host, an AWS bucket, and the disk" do
      expect(described_class.storage(r2)).to eq(provider: "s3", description: "bucket media at acct.r2.cloudflarestorage.com")
      expect(described_class.storage({ "STORAGE_PROVIDER" => "s3", "S3_BUCKET" => "b" }))
        .to eq(provider: "s3", description: "bucket b on AWS S3")
      expect(described_class.storage(disk)).to eq(provider: "local", description: "the server's disk (/srv/files)")
      expect(described_class.storage(disk, with_folder: false)[:description]).to eq("the server's disk")
      expect(described_class.storage({})).to eq(provider: "local", description: "the server's disk")
    end
  end

  describe ".same_storage?" do
    it "compares the kind, and a bucket's endpoint and name, not its keys or the disk folder" do
      expect(described_class.same_storage?(r2, r2.merge("S3_SECRET_ACCESS_KEY" => "other"))).to be(true)
      expect(described_class.same_storage?(r2, r2.merge("S3_BUCKET" => "other"))).to be(false)
      expect(described_class.same_storage?(r2, r2.merge("S3_ENDPOINT" => "https://s3.us-west-004.backblazeb2.com"))).to be(false)
      expect(described_class.same_storage?(r2, disk)).to be(false)
      expect(described_class.same_storage?(disk, { "STORAGE_PROVIDER" => "local" })).to be(true)
    end
  end

  describe ".show" do
    it "describes the backup and this server's storage, and the backup's settings only when opened" do
      shown = described_class.show(snapshot, has_settings: true, this_server: disk)

      expect(shown).to eq(
        backup: { id: "20261213-020000", created_at: "2026-12-13T02:00:00Z", app_version: "0.13.0", assets: 3,
                  files: 5, bytes: 120, storage_provider: "s3", has_settings: true },
        this_server: { storage: { provider: "local", description: "the server's disk (/srv/files)" } }
      )

      opened = described_class.show(snapshot, has_settings: true, this_server: disk, settings_env: r2)
      expect(opened[:settings]).to eq(opened: true, same_storage: false,
                                      storage: { provider: "s3", description: "bucket media at acct.r2.cloudflarestorage.com" })
      expect(opened.to_json).not_to include("very-secret", "key-id")
    end
  end

  describe ".parse_settings" do
    it "reads the KEY='value' lines a backup saves" do
      text = Backups::SettingsFile.render(r2.merge("SMTP_HOST" => "smtp.example.org"))

      expect(described_class.parse_settings(text)).to include(r2.slice("STORAGE_PROVIDER", "S3_BUCKET").merge("SMTP_HOST" => "smtp.example.org"))
      expect(described_class.parse_settings("# a comment\nnot a setting\nA_B='x=y'\n")).to eq("A_B" => "x=y")
    end
  end

  it "leaves credentials in the endpoint out of the description" do
    env = { "STORAGE_PROVIDER" => "s3", "S3_ENDPOINT" => "https://key:s/cr@t@minio.example.org:9000/base", "S3_BUCKET" => "media" }
    expect(Backups::Describe.storage(env)).to eq(provider: "s3", description: "bucket media at minio.example.org:9000")
  end
end
