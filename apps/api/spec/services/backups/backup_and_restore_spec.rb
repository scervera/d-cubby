require "rails_helper"
require "open3"

# Runs the real pg_dump and pg_restore, so it needs PostgreSQL client tools at least as new as
# the server (set PG_BIN_DIR when an older pg_dump comes first on the PATH).
RSpec.describe "Backups", :pg_tools do
  self.use_transactional_tests = false

  let(:root) { Dir.mktmpdir("d-cubby-backups") }
  let(:passphrase) { "correct horse battery staple" }
  let(:owner) { create_user(role: "owner") }
  let(:scratch_db) { "#{ActiveRecord::Base.connection_db_config.database}_restore" }

  before do
    client = Backups::Database.new.client_version.to_i
    server = ActiveRecord::Base.connection.select_value("SHOW server_version").to_i
    skip "pg_dump #{client} is older than the database (#{server}); set PG_BIN_DIR" if client < server
  end

  after do
    FileUtils.rm_rf(root)
    tables = ActiveRecord::Base.connection.tables - %w[schema_migrations ar_internal_metadata]
    ActiveRecord::Base.connection.truncate_tables(*tables)
    Backups::Database.new.send(:run, "dropdb", "--force", "--if-exists", scratch_db)
  end

  def make_asset(name, bytes)
    Dam::Asset.new(name: name, tenant: organization, user: owner).tap do |asset|
      asset.file.attach(io: StringIO.new(bytes), filename: name, content_type: "text/plain")
      asset.save!
    end
  end

  def backup(**options)
    Backups::Create.new(root: root, passphrase: passphrase, **options).call
  end

  # Through the storage service, so these run on disk and in an S3 bucket alike.
  def storage = ActiveStorage::Blob.service
  def stored(blob) = storage.download(blob.key)

  describe Backups::Create do
    it "saves the database, the encrypted settings and every stored file" do
      asset = make_asset("a.txt", "first file")

      result = with_env("SMTP_HOST" => "smtp.example.org") { backup }

      snapshot = result.snapshot
      expect(snapshot.id).to match(Backups::Catalog::ID_PATTERN)
      expect(snapshot.manifest).to include("app_version" => DCubby::VERSION, "schema_version" => ActiveRecord::Migrator.current_version)
      expect(snapshot.assets).to eq(1)
      expect(snapshot.manifest.dig("database", "sha256")).to eq(Digest::SHA256.file(snapshot.path("database.dump")).hexdigest)

      settings = Backups::SettingsCrypto.decrypt(File.read(snapshot.path("settings.env.enc")), passphrase)
      expect(settings).to include("SMTP_HOST='smtp.example.org'")

      copy = Backups::Catalog.file_path(root, asset.file.blob.key)
      expect(File.read(copy)).to eq("first file")
      expect(File.readlines(snapshot.path("files.txt"), chomp: true)).to include(asset.file.blob.key)
      expect(File.read(File.join(root, "README.txt"))).to include("there is no reset")
    end

    it "copies only the files the folder doesn't have yet" do
      make_asset("a.txt", "first file")
      first = backup
      travel 1.minute
      make_asset("b.txt", "second file")

      second = backup

      expect(first.copied).to eq(1)
      expect(second).to have_attributes(copied: 1, already_there: 1)
      expect(Backups::Catalog.new(root).snapshots.map(&:id)).to eq([ second.snapshot.id, first.snapshot.id ])
    end

    it "reports a file that no longer matches its checksum, and still keeps it" do
      asset = make_asset("a.txt", "first file")
      storage.upload(asset.file.blob.key, StringIO.new("damaged!!!"))

      result = backup

      expect(result.mismatched).to eq([ asset.file.blob.key ])
      expect(File.read(Backups::Catalog.file_path(root, asset.file.blob.key))).to eq("damaged!!!")
    end

    it "leaves no half-made backup when it fails" do
      make_asset("a.txt", "first file")
      allow_any_instance_of(Backups::Database).to receive(:dump).and_raise(Backups::Error, "pg_dump failed: disk full")

      expect { backup }.to raise_error(Backups::Error, /disk full/)
      expect(Dir.children(File.join(root, "snapshots"))).to be_empty
    end

    it "refuses to run without a folder or a passphrase" do
      expect { Backups::Create.new(root: nil, passphrase: passphrase).call }.to raise_error(Backups::NotConfigured, /dcubby backup setup/)
      expect { Backups::Create.new(root: root, passphrase: nil).call }.to raise_error(Backups::NotConfigured)
      expect { Backups::Create.new(root: File.join(root, "gone"), passphrase: passphrase).call }
        .to raise_error(Backups::Error, /is the disk attached/)
    end

    it "refuses to run while another backup holds the folder" do
      File.open(File.join(root, ".lock"), File::RDWR | File::CREAT) do |lock|
        lock.flock(File::LOCK_EX)
        expect { backup }.to raise_error(Backups::AlreadyRunning)
      end
    end
  end

  describe Backups::Restore do
    it "restores the database from the backup into an empty database" do
      make_asset("a.txt", "first file")
      backup
      make_asset("b.txt", "made after the backup")

      Backups::Restore.new(source: root).restore_database(database: scratch_db)

      config = ActiveRecord::Base.connection_db_config.configuration_hash
      conn = PG.connect(host: config[:host], port: config[:port], user: config[:username], password: config[:password], dbname: scratch_db)
      expect(conn.exec("SELECT name FROM dam_assets").column_values(0)).to eq([ "a.txt" ])
      expect(conn.exec("SELECT count(*) FROM schema_migrations").getvalue(0, 0).to_i).to be > 0
      conn.close
    end

    it "copies back stored files that are missing, and leaves the others alone" do
      gone = make_asset("a.txt", "first file")
      kept = make_asset("b.txt", "second file")
      backup
      storage.delete(gone.file.blob.key)

      result = Backups::Restore.new(source: root).restore_files

      expect(result).to include(files_restored: 1, files_present: 1, missing: [])
      expect(stored(gone.file.blob)).to eq("first file")
      expect(stored(kept.file.blob)).to eq("second file")
    end

    it "includes a document's older versions" do
      document = make_asset("a.txt", "first version")
      old = document.file.blob
      latest = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("second version"), filename: "a.txt", content_type: "text/plain")
      Dam::DocumentVersions.check_in(document, latest, user: owner, filename: "a.txt")
      expect(backup.copied).to eq(2)
      storage.delete(old.key)

      result = Backups::Restore.new(source: root).restore_files

      expect(result).to include(files_restored: 1, files_present: 1, missing: [])
      expect(Dam::AssetVersion.find_by!(number: 1).file.download).to eq("first version")
      expect(Dam::Asset.find(document.id).file.download).to eq("second version")
    end

    describe "moving the library into this server's storage" do
      let(:this_storage) { ActiveStorage::Blob.service.name.to_s }
      # A kind of storage this server doesn't use, as a backup from another server would name.
      let(:other_provider) { Integrations.storage_provider == "s3" ? "local" : "s3" }

      # As a backup made where the files were kept in other storage ("local": this server's
      # disk, in storage.yml) restores: its file records name that storage.
      def as_if_kept_elsewhere(blob)
        blob.update_columns(service_name: "local")
        storage.delete(blob.key)
      end

      it "records every file as in this server's storage and copies it there from the backup" do
        asset = make_asset("a.txt", "first file")
        present = make_asset("b.txt", "second file")
        backup
        as_if_kept_elsewhere(asset.file.blob)
        present.file.blob.update_columns(service_name: "local")

        restore = Backups::Restore.new(source: root, migrate_storage: true)
        moved = restore.move_to_this_storage
        result = restore.restore_files

        expect(moved).to eq(2)
        expect(ActiveStorage::Blob.distinct.pluck(:service_name)).to eq([ this_storage ])
        expect(result).to include(files_restored: 1, files_present: 1, missing: [])
        expect(stored(asset.file.blob.reload)).to eq("first file")
      end

      it "refuses a backup from another kind of storage unless it's moving the library" do
        make_asset("a.txt", "first file")
        snapshot = backup.snapshot
        File.write(snapshot.path("manifest.json"), snapshot.manifest.merge("storage_provider" => other_provider).to_json)

        expect { Backups::Restore.new(source: root).check_storage! }.to raise_error(Backups::Error, /--migrate-storage/)
        expect { Backups::Restore.new(source: root, migrate_storage: true).check_storage! }.not_to raise_error
      end

      it "accepts a backup from the same kind of storage, and an older one that doesn't say" do
        make_asset("a.txt", "first file")
        snapshot = backup.snapshot

        expect { Backups::Restore.new(source: root).check_storage! }.not_to raise_error
        File.write(snapshot.path("manifest.json"), snapshot.manifest.except("storage_provider").to_json)
        expect { Backups::Restore.new(source: root).check_storage! }.not_to raise_error
      end
    end

    it "refuses a backup made by a newer D-cubby" do
      make_asset("a.txt", "first file")
      snapshot = backup.snapshot
      manifest = snapshot.manifest.merge("schema_version" => 99_990_101_000_000, "app_version" => "9.0.0")
      File.write(snapshot.path("manifest.json"), manifest.to_json)

      expect { Backups::Restore.new(source: root).check! }.to raise_error(Backups::Error, /made by D-cubby 9.0.0.*dcubby upgrade/)
    end

    it "refuses a damaged database dump" do
      make_asset("a.txt", "first file")
      snapshot = backup.snapshot
      File.open(snapshot.path("database.dump"), "ab") { |f| f.write("junk") }

      expect { Backups::Restore.new(source: root).check! }.to raise_error(Backups::Error, /damaged/)
    end

    it "says when the backup asked for isn't there" do
      make_asset("a.txt", "first file")
      backup

      expect { Backups::Restore.new(source: root, id: "20000101-000000").check! }.to raise_error(Backups::Error, /no backup 20000101-000000/)
    end
  end

  describe "bin/backup-tool" do
    def tool(*args, stdin: "", env: {})
      Open3.capture3(env, Rails.root.join("bin/backup-tool").to_s, *args, stdin_data: stdin)
    end

    it "lists backups and shows one" do
      make_asset("a.txt", "first file")
      id = backup.snapshot.id

      out, _err, status = tool("list", root)
      expect(status).to be_success
      expect(out.split("\t").first(4)).to eq([ id, Backups::Catalog.new(root).find(id).created_at, DCubby::VERSION, "1" ])

      out, = tool("show", root, "latest")
      expect(out).to include("ID=#{id}\n", "SETTINGS=yes\n", "STORAGE=#{Integrations.storage_provider}\n")
    end

    it "lists backups as JSON, with whether each holds settings" do
      make_asset("a.txt", "first file")
      id = backup.snapshot.id

      out, _err, status = tool("list-json", root)

      expect(status).to be_success
      expect(JSON.parse(out)).to contain_exactly(include("id" => id, "assets" => 1, "app_version" => DCubby::VERSION,
                                                         "storage_provider" => Integrations.storage_provider, "has_settings" => true))
    end

    it "shows a backup as JSON, with where its settings keep the files only once they're opened" do
      make_asset("a.txt", "first file")
      bucket = { "STORAGE_PROVIDER" => "s3", "S3_ENDPOINT" => "https://acct.r2.cloudflarestorage.com", "S3_BUCKET" => "media",
                 "S3_SECRET_ACCESS_KEY" => "very-secret" }
      id = with_env(bucket) { backup.snapshot.id }
      this_server = { "STORAGE_PROVIDER" => "local", "STORAGE_HOST_PATH" => "/srv/files" }

      out, _err, status = tool("show-json", root, id, env: this_server)
      expect(status).to be_success
      shown = JSON.parse(out)
      expect(shown["backup"]).to include("id" => id, "has_settings" => true)
      expect(shown["this_server"]).to eq("storage" => { "provider" => "local", "description" => "the server's disk (/srv/files)" })
      expect(shown).not_to have_key("settings")

      out, _err, status = tool("show-json", root, id, stdin: "#{passphrase}\n", env: this_server)
      expect(status).to be_success
      expect(JSON.parse(out)["settings"]).to eq("opened" => true, "same_storage" => false,
                                                 "storage" => { "provider" => "s3", "description" => "bucket media at acct.r2.cloudflarestorage.com" })
      expect(out).not_to include("very-secret")

      out, _err, status = tool("show-json", root, id, stdin: "wrong passphrase!!\n", env: this_server)
      expect(status.exitstatus).to eq(2)
      expect(out).to be_empty
    end

    it "opens the settings only with the right passphrase" do
      make_asset("a.txt", "first file")
      id = with_env("SMTP_HOST" => "smtp.example.org") { backup.snapshot.id }

      out, _err, status = tool("decrypt-settings", root, id, stdin: "#{passphrase}\n")
      expect(status).to be_success
      expect(out).to include("SMTP_HOST='smtp.example.org'")

      out, err, status = tool("decrypt-settings", root, id, stdin: "wrong passphrase!!\n")
      expect(status.exitstatus).to eq(2)
      expect(out).to be_empty
      expect(err).to include("doesn't open")
    end
  end
end
