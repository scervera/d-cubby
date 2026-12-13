require "rails_helper"

# Runs the real pg_dump (see backup_and_restore_spec.rb).
RSpec.describe "Backup runs, pruning and the schedule" do
  self.use_transactional_tests = false

  let(:root) { Dir.mktmpdir("d-cubby-backups") }
  let!(:owner) { create_user(role: "owner") }

  before do
    client = Backups::Database.new.client_version.to_i
    server = ActiveRecord::Base.connection.select_value("SHOW server_version").to_i
    skip "pg_dump #{client} is older than the database (#{server}); set PG_BIN_DIR" if client < server
  end

  around do |example|
    with_env("BACKUP_PATH" => root, "BACKUP_PASSPHRASE" => "correct horse battery staple", "BACKUP_HOST_PATH" => "/srv/backups") { example.run }
  end

  after do
    FileUtils.rm_rf(root)
    tables = ActiveRecord::Base.connection.tables - %w[schema_migrations ar_internal_metadata]
    ActiveRecord::Base.connection.truncate_tables(*tables)
  end

  def make_asset(name, bytes)
    Dam::Asset.new(name: name, tenant: organization, user: owner).tap do |asset|
      asset.file.attach(io: StringIO.new(bytes), filename: name, content_type: "text/plain")
      asset.save!
    end
  end

  def backup_now(**options)
    run = Backups::Run.call(trigger: "manual", **options)
    travel 1.second
    run
  end

  describe Backups::Run do
    it "records a backup that worked" do
      make_asset("a.txt", "first file")

      run = backup_now(requested_by: owner)

      expect(run).to have_attributes(status: "succeeded", trigger: "manual", requested_by: owner, assets_count: 1, files_copied: 1, error: nil)
      expect(run.snapshot_id).to eq(Backups::Catalog.new(root).snapshots.first.id)
      expect(run.finished_at).to be_present
    end

    it "records a backup that failed, and emails the owner and admins" do
      admin = create_user(role: "admin")
      create_user(role: "admin", disabled_at: Time.current)
      allow_any_instance_of(Backups::Database).to receive(:dump).and_raise(Backups::Error, "pg_dump failed: disk full")

      run = with_env("SMTP_HOST" => "smtp.example.org") { perform_enqueued_jobs { backup_now } }

      expect(run).to have_attributes(status: "failed", error: "pg_dump failed: disk full")
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to contain_exactly(owner.email, admin.email)
      expect(mail.subject).to include("backup failed")
      expect(mail.body.encoded).to include("disk full", "No backup has worked on this server yet", "/settings/backups")
    ensure
      ActionMailer::Base.deliveries.clear
    end

    it "sends no email when email isn't set up" do
      allow_any_instance_of(Backups::Database).to receive(:dump).and_raise(Backups::Error, "boom")

      expect { with_env("SMTP_HOST" => nil) { backup_now } }.not_to have_enqueued_mail(BackupMailer, :failed)
    end

    it "keeps only the newest backups the organization asks for" do
      organization.update!(backup_keep: 2)
      make_asset("a.txt", "first file")
      first = backup_now
      deleted = make_asset("b.txt", "second file")
      backup_now
      deleted.file.purge
      deleted.destroy!
      third = backup_now
      fourth = backup_now

      expect(Backups::Catalog.new(root).snapshots.map(&:id)).to eq([ fourth.snapshot_id, third.snapshot_id ])
      expect(third.pruned_count).to eq(1)
      expect(Dir.glob(File.join(root, "files/*/*/*")).size).to eq(1)
      expect(BackupRun.find(first.id).status).to eq("succeeded")
    end

    it "marks a run left running by a stopped worker as interrupted" do
      make_asset("a.txt", "first file")
      stale = BackupRun.create!(trigger: "scheduled", status: "running", started_at: 1.hour.ago)

      backup_now

      expect(stale.reload).to have_attributes(status: "failed", error: /Stopped before it finished/)
    end

    it "records nothing when another backup holds the folder" do
      File.open(File.join(root, ".lock"), File::RDWR | File::CREAT) do |lock|
        lock.flock(File::LOCK_EX)
        expect { Backups::Run.call(trigger: "scheduled") }.to raise_error(Backups::AlreadyRunning)
      end
      expect(BackupRun.count).to eq(0)
    end

    it "leaves the backup history out of backups" do
      make_asset("a.txt", "first file")
      backup_now
      snapshot = Backups::Catalog.new(root).snapshots.first
      pg_restore = ENV["PG_BIN_DIR"].present? ? File.join(ENV["PG_BIN_DIR"], "pg_restore") : "pg_restore"
      contents, = Open3.capture2(pg_restore, "--data-only", "--table=backup_runs", "--file=-", snapshot.path("database.dump"))

      expect(contents).not_to include("COPY public.backup_runs")
    end
  end

  describe Backups::Prune do
    it "leaves every file when a kept backup has no file list" do
      make_asset("a.txt", "first file")
      backup_now
      backup_now
      File.delete(File.join(Backups::Catalog.new(root).snapshots.first.dir, "files.txt"))

      Backups::Prune.new(root: root, keep: 1).call

      expect(Dir.glob(File.join(root, "files/*/*/*")).size).to eq(1)
    end
  end

  describe BackupSchedulerJob do
    it "starts a backup in the organization's hour, once" do
      organization.update!(backup_hour: 2)
      at_two = Time.utc(2026, 12, 14, 2, 0, 5)

      expect { described_class.perform_now(at_two) }.to have_enqueued_job(BackupJob).with("scheduled")
      BackupRun.create!(trigger: "scheduled", started_at: at_two + 1.minute)
      expect { described_class.perform_now(at_two + 30.minutes) }.not_to have_enqueued_job(BackupJob)
      expect { described_class.perform_now(at_two + 1.hour) }.not_to have_enqueued_job(BackupJob)
    end

    it "does nothing when the schedule is off or backups aren't set up" do
      expect { described_class.perform_now(Time.utc(2026, 12, 14, 2)) }.not_to have_enqueued_job(BackupJob)
      organization.update!(backup_hour: 2)
      expect { with_env("BACKUP_PATH" => nil) { described_class.perform_now(Time.utc(2026, 12, 14, 2)) } }.not_to have_enqueued_job(BackupJob)
    end

    it "says when the next backup starts" do
      organization.update!(backup_hour: 2)

      expect(described_class.next_run_at(organization, Time.utc(2026, 12, 14, 1, 30))).to eq(Time.utc(2026, 12, 14, 2))
      expect(described_class.next_run_at(organization, Time.utc(2026, 12, 14, 2, 30))).to eq(Time.utc(2026, 12, 15, 2))
    end
  end
end
