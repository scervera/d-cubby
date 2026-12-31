require "rails_helper"

# The off-site copy, against a folder that stands in for the bucket (FolderStore below has
# the same interface as Backups::Offsite::S3Store). Runs the real pg_dump, like
# backup_and_restore_spec.rb. S3Store itself is tested against a real S3-compatible server
# when OFFSITE_TEST_ENDPOINT is set (see the end of this file).
RSpec.describe "Off-site backup copies" do
  self.use_transactional_tests = false

  # A bucket in a folder: keys are paths under it.
  class FolderStore
    attr_reader :root, :uploads

    def initialize(root)
      @root = root
      @uploads = []
    end

    def list(dir)
      Dir.glob(File.join(@root, dir, "**", "*")).select { |p| File.file?(p) }
         .to_h { |p| [ p.delete_prefix("#{@root}/"), File.size(p) ] }
    end

    def upload(key, path)
      @uploads << key
      FileUtils.mkdir_p(File.dirname(File.join(@root, key)))
      FileUtils.cp(path, File.join(@root, key))
    end

    def download(key, path) = FileUtils.cp(File.join(@root, key), path)

    def write(key, data)
      FileUtils.mkdir_p(File.dirname(File.join(@root, key)))
      File.write(File.join(@root, key), data)
    end

    def read(key) = File.file?(File.join(@root, key)) ? File.read(File.join(@root, key)) : nil

    def delete(keys) = keys.each { |key| FileUtils.rm_f(File.join(@root, key)) }
  end

  let(:root) { Dir.mktmpdir("d-cubby-backups") }
  let(:bucket) { Dir.mktmpdir("d-cubby-bucket") }
  let(:store) { FolderStore.new(bucket) }
  let!(:owner) { create_user(role: "owner") }
  let(:offsite_env) do
    { "BACKUP_OFFSITE_BUCKET" => "backups", "BACKUP_OFFSITE_ACCESS_KEY_ID" => "id", "BACKUP_OFFSITE_SECRET_ACCESS_KEY" => "secret",
      "BACKUP_OFFSITE_ENDPOINT" => "https://abc.r2.cloudflarestorage.com", "BACKUP_OFFSITE_PREFIX" => "lib" }
  end

  before do
    client = Backups::Database.new.client_version.to_i
    server = ActiveRecord::Base.connection.select_value("SHOW server_version").to_i
    skip "pg_dump #{client} is older than the database (#{server}); set PG_BIN_DIR" if client < server
    allow(Backups::Offsite).to receive(:store).and_return(store)
  end

  around do |example|
    with_env("BACKUP_PATH" => root, "BACKUP_PASSPHRASE" => "correct horse battery staple", **offsite_env) { example.run }
  end

  after do
    FileUtils.rm_rf(root)
    FileUtils.rm_rf(bucket)
    tables = ActiveRecord::Base.connection.tables - %w[schema_migrations ar_internal_metadata]
    ActiveRecord::Base.connection.truncate_tables(*tables)
  end

  def make_asset(name, bytes)
    Dam::Asset.new(name: name, tenant: organization, user: owner).tap do |asset|
      asset.file.attach(io: StringIO.new(bytes), filename: name, content_type: "text/plain")
      asset.save!
    end
  end

  def backup_now
    run = Backups::Run.call(trigger: "manual")
    travel 1.second
    run
  end

  def bucket_files = store.list("files/").keys.map { |k| File.basename(k) }

  it "describes where copies go without the keys" do
    expect(Backups::Offsite.location).to eq("abc.r2.cloudflarestorage.com: backups/lib")
    expect(Integrations.status[:offsite]).to eq(configured: true, location: "abc.r2.cloudflarestorage.com: backups/lib")
    expect(Integrations.status.to_json).not_to include("secret")
    expect(with_env("BACKUP_OFFSITE_ENDPOINT" => "http://nas.local:9000") { Backups::Offsite.location }).to eq("nas.local:9000: backups/lib")
    expect(with_env("BACKUP_OFFSITE_ENDPOINT" => nil) { Backups::Offsite.location }).to eq("AWS S3: backups/lib")
  end

  it "copies each backup off-site, sending only the files the bucket doesn't have" do
    asset = make_asset("a.txt", "first file")

    first = backup_now
    expect(first).to have_attributes(status: "succeeded", offsite_status: "succeeded", offsite_files_copied: 1, offsite_error: nil)
    expect(store.list("snapshots/").keys).to contain_exactly(
      *%w[database.dump settings.env.enc files.txt manifest.json].map { |n| "snapshots/#{first.snapshot_id}/#{n}" }
    )
    expect(store.uploads.last).to eq("snapshots/#{first.snapshot_id}/manifest.json")
    expect(bucket_files).to eq([ asset.file.blob.key ])

    make_asset("b.txt", "second file")
    second = backup_now
    expect(second.offsite_files_copied).to eq(1)
    expect(Backups::Offsite.snapshots(store).map(&:id)).to eq([ second.snapshot_id, first.snapshot_id ])
  end

  it "keeps the same number of backups off-site, and removes files none of them needs" do
    organization.update!(backup_keep: 1)
    deleted = make_asset("a.txt", "first file")
    backup_now
    kept = make_asset("b.txt", "second file")
    deleted.file.purge
    deleted.destroy!
    second = backup_now

    expect(Backups::Offsite.snapshots(store).map(&:id)).to eq([ second.snapshot_id ])
    expect(bucket_files).to eq([ kept.file.blob.key ])
  end

  it "removes copies left unfinished by a copy that stopped" do
    store.write("snapshots/20200101-000000/database.dump", "half")
    make_asset("a.txt", "first file")
    run = backup_now

    expect(Backups::Offsite.snapshot_keys(store.list("snapshots/")).keys).to eq([ run.snapshot_id ])
  end

  it "still makes the backup when the off-site copy fails, and emails the owner" do
    make_asset("a.txt", "first file")
    allow(store).to receive(:upload).and_raise(Seahorse::Client::NetworkingError.new(SocketError.new("getaddrinfo: nodename nor servname provided")))

    run = with_env("SMTP_HOST" => "smtp.example.org") { perform_enqueued_jobs { backup_now } }

    expect(run).to have_attributes(status: "succeeded", offsite_status: "failed")
    expect(run.offsite_error).to include("getaddrinfo")
    expect(Backups::Catalog.new(root).snapshots.map(&:id)).to eq([ run.snapshot_id ])
    mail = ActionMailer::Base.deliveries.last
    expect(mail.subject).to include("wasn't copied off-site")
    expect(mail.body.encoded).to include("getaddrinfo", "No backup has been copied off-site yet", "backups/lib")
  ensure
    ActionMailer::Base.deliveries.clear
  end

  it "skips the off-site copy when it isn't set up" do
    make_asset("a.txt", "first file")
    run = with_env("BACKUP_OFFSITE_BUCKET" => nil) { backup_now }

    expect(run).to have_attributes(status: "succeeded", offsite_status: nil)
    expect(store.uploads).to be_empty
  end

  it "shows the off-site copy in Settings → Backups" do
    make_asset("a.txt", "first file")
    run = backup_now

    data = BackupsPresenter.call(organization)
    expect(data[:offsite]).to include(configured: true, location: "abc.r2.cloudflarestorage.com: backups/lib", last_snapshot_id: run.snapshot_id)
    expect(data[:runs].first).to include("offsite_status" => "succeeded", "offsite_files_copied" => 1)
  end

  describe "describing the backups off-site, for programs" do
    # This server, as it runs the specs: on disk, or in an S3 bucket.
    let(:this_server) { ENV.to_h }

    it "lists them, with whether each holds settings" do
      make_asset("a.txt", "first file")
      run = backup_now

      expect(Backups::Offsite.describe_snapshots(store))
        .to contain_exactly(include(id: run.snapshot_id, assets: 1, has_settings: true))
    end

    it "shows one, with where its settings keep the files only with the right passphrase" do
      make_asset("a.txt", "first file")
      run = backup_now

      shown = Backups::Offsite.describe_snapshot(store, "latest", this_server: this_server)
      expect(shown[:backup]).to include(id: run.snapshot_id, has_settings: true)
      expect(shown).not_to have_key(:settings)

      opened = Backups::Offsite.describe_snapshot(store, run.snapshot_id, passphrase: "correct horse battery staple",
                                                                          this_server: this_server)
      expect(opened[:settings]).to include(opened: true, same_storage: true)

      expect { Backups::Offsite.describe_snapshot(store, "latest", passphrase: "not the passphrase", this_server: this_server) }
        .to raise_error(Backups::SettingsCrypto::WrongPassphrase)
      expect { Backups::Offsite.describe_snapshot(store, "20000101-000000") }.to raise_error(Backups::Error, /no backup 20000101-000000/)
    end
  end

  describe Backups::Offsite::Pull do
    it "downloads a backup into an empty folder, ready to restore" do
      asset = make_asset("a.txt", "first file")
      run = backup_now
      other = Dir.mktmpdir("d-cubby-new-server")

      id = described_class.new(root: other, id: "latest", store: store).call

      expect(id).to eq(run.snapshot_id)
      catalog = Backups::Catalog.new(other)
      snapshot = catalog.find(id)
      expect(snapshot.assets).to eq(1)
      expect(File.read(catalog.file_path(asset.file.blob.key))).to eq("first file")
      expect(Dir.glob(File.join(other, "snapshots", "*.partial"))).to be_empty

      restore = Backups::Restore.new(source: other, id: id)
      expect { restore.check! }.not_to raise_error
    ensure
      FileUtils.rm_rf(other) if other
    end

    it "downloads only the files the folder is missing" do
      make_asset("a.txt", "first file")
      run = backup_now
      allow(store).to receive(:download).and_call_original

      described_class.new(root: root, id: run.snapshot_id, store: store).call

      expect(store).not_to have_received(:download)
    end

    it "says when there's no such backup off-site" do
      expect { described_class.new(root: root, id: "latest", store: store).call }.to raise_error(Backups::Error, /no backups off-site/)
      make_asset("a.txt", "first file")
      backup_now
      expect { described_class.new(root: root, id: "20000101-000000", store: store).call }
        .to raise_error(Backups::Error, /no backup 20000101-000000 off-site/)
    end
  end

  describe Integrations::OffsiteCheck do
    it "writes, lists, reads and deletes a test object" do
      result = described_class.new.call

      expect(result.ok).to be(true)
      expect(result.message).to include("backups/lib")
      expect(store.list("d-cubby-check/")).to be_empty
    end

    it "says when it isn't set up" do
      result = with_env("BACKUP_OFFSITE_BUCKET" => nil) { described_class.new.call }

      expect(result).to have_attributes(ok: false, message: Backups::Offsite::NOT_CONFIGURED)
    end
  end
end

# Against a real S3-compatible server, for example MinIO:
#   docker run -d -p 9000:9000 minio/minio server /data
#   OFFSITE_TEST_ENDPOINT=http://localhost:9000 OFFSITE_TEST_BUCKET=test \
#   OFFSITE_TEST_KEY=minioadmin OFFSITE_TEST_SECRET=minioadmin bundle exec rspec spec/services/backups/offsite_spec.rb
# bin/test-garage rspec sets these for its Garage server (OFFSITE_TEST_REGION=garage).
RSpec.describe Backups::Offsite::S3Store do
  before { skip "set OFFSITE_TEST_ENDPOINT to test against a real S3-compatible server" if ENV["OFFSITE_TEST_ENDPOINT"].blank? }

  let(:store) do
    described_class.new(bucket: ENV.fetch("OFFSITE_TEST_BUCKET", "test"), prefix: "spec-#{SecureRandom.hex(4)}",
                        endpoint: ENV["OFFSITE_TEST_ENDPOINT"], region: ENV.fetch("OFFSITE_TEST_REGION", "us-east-1"), force_path_style: true,
                        access_key_id: ENV.fetch("OFFSITE_TEST_KEY", "minioadmin"),
                        secret_access_key: ENV.fetch("OFFSITE_TEST_SECRET", "minioadmin"))
  end

  it "writes, lists, uploads, downloads and deletes" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a"), "file a")
      store.upload("files/ab/cd/abcd1", File.join(dir, "a"))
      store.write("snapshots/1/manifest.json", "{}")

      expect(store.list("files/")).to eq("files/ab/cd/abcd1" => 6)
      expect(store.read("snapshots/1/manifest.json")).to eq("{}")
      expect(store.read("snapshots/1/nothing")).to be_nil
      store.download("files/ab/cd/abcd1", File.join(dir, "b"))
      expect(File.read(File.join(dir, "b"))).to eq("file a")

      store.delete(%w[files/ab/cd/abcd1 snapshots/1/manifest.json])
      expect(store.list("")).to be_empty
    end
  end
end
