# Backups (see app/services/backups.rb). Usually run through the dcubby command:
#   bin/rails d_cubby:backup:run                          make a backup now (dcubby backup)
#   RESTORE_FROM=/restore BACKUP_ID=20261213-020000 \
#     bin/rails d_cubby:backup:restore                    put one back (dcubby restore);
#                                                         CHECK_ONLY=1: only check it can be restored;
#                                                         MIGRATE_STORAGE=1: move the library into this
#                                                         server's storage (--migrate-storage)
#   bin/rails d_cubby:backup:offsite:list                 the backups off-site (dcubby backup list --offsite);
#                                                         FORMAT=json: as JSON (Backups::Describe)
#   BACKUP_ID=20261213-020000 \
#     bin/rails d_cubby:backup:offsite:show               one backup off-site as JSON (dcubby backup show
#                                                         --offsite --json); with the backup passphrase on
#                                                         stdin, also where its settings keep the files
#   PULL_INTO=/restore BACKUP_ID=20261213-020000 \
#     bin/rails d_cubby:backup:offsite:pull               download one into a backup folder, to restore
#                                                         from there (dcubby restore --offsite); prints its id
#   bin/rails d_cubby:check:backups                       check the folder and tools
#   bin/rails d_cubby:check:offsite                       check the off-site bucket
# Exit status is non-zero on failure.
namespace :d_cubby do
  namespace :backup do
    human = ->(bytes) { ActiveSupport::NumberHelper.number_to_human_size(bytes) }

    task run: :environment do
      run = Backups::Run.call(trigger: "cli", log: ->(message) { puts message })
      abort "FAIL #{run.error}" unless run.status == "succeeded"

      folder = ENV["BACKUP_HOST_PATH"].presence || Backups.path
      puts "OK   backup #{run.snapshot_id}: #{run.assets_count} assets, #{run.files_count} files " \
           "(#{run.files_copied} new, #{human.call(run.bytes_copied)}), in #{File.join(folder, 'snapshots', run.snapshot_id)}"
      warn "WARN #{run.missing_count} file(s) were deleted while the backup ran and aren't in it" if run.missing_count.positive?
      if run.mismatched_count.positive?
        warn "WARN #{run.mismatched_count} file(s) don't match their checksum (damaged in storage?); see the backup's manifest.json"
      end
      case run.offsite_status
      when "succeeded"
        puts "OK   copied off-site to #{Backups::Offsite.location} (#{run.offsite_files_copied} new files, #{human.call(run.offsite_bytes_copied)})"
      when "failed"
        warn "WARN the backup wasn't copied off-site: #{run.offsite_error}"
      end
      puts "     The settings in it are encrypted with your backup passphrase: keep the passphrase safe, away from this server."
    rescue Backups::Error => e
      warn "FAIL #{e.message}"
      exit 1
    end

    task restore: :environment do
      source = ENV["RESTORE_FROM"].presence || Backups.path || abort("FAIL set RESTORE_FROM to the backup folder")
      restore = Backups::Restore.new(source: source, id: ENV["BACKUP_ID"], migrate_storage: ENV["MIGRATE_STORAGE"].present?,
                                     log: ->(message) { puts message })
      if ENV["CHECK_ONLY"].present?
        restore.check!
        next puts("OK   backup #{restore.snapshot.id} can be restored on this server")
      end

      result = restore.call
      puts "OK   restored backup #{result.snapshot.id} (made #{result.snapshot.created_at} by D-cubby #{result.snapshot.app_version}): " \
           "#{result.files_restored} files copied back, #{result.files_present} already in storage"
      if ENV["MIGRATE_STORAGE"].present?
        puts "OK   the library now keeps its files in #{Backups.storage_name(Integrations.storage_provider)} " \
             "(#{result.files_moved} files moved there from other storage)"
      end
      if result.missing.any?
        warn "WARN #{result.missing.size} file(s) the database needs aren't in the backup folder: #{result.missing.first(5).join(', ')}"
      end
    rescue Backups::Error => e
      warn "FAIL #{e.message}"
      exit 1
    end
  end

  namespace :backup do
    namespace :offsite do
      # One backup per line, newest first, tab-separated as bin/backup-tool list prints them.
      task list: :environment do
        store = Backups::Offsite.store
        next puts(JSON.generate(Backups::Offsite.describe_snapshots(store))) if ENV["FORMAT"] == "json"

        Backups::Offsite.snapshots(store).each do |s|
          puts [ s.id, s.created_at, s.app_version, s.assets, s.files, s.bytes ].join("\t")
        end
      rescue Backups::Error, Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
        warn "FAIL #{e.message}"
        exit 1
      end

      # The passphrase, if any, comes on stdin. Exit status 2: it doesn't open the settings.
      task show: :environment do
        passphrase = $stdin.tty? ? nil : $stdin.gets.to_s.chomp
        puts JSON.generate(Backups::Offsite.describe_snapshot(Backups::Offsite.store, ENV["BACKUP_ID"], passphrase: passphrase))
      rescue Backups::SettingsCrypto::WrongPassphrase
        warn "FAIL That passphrase doesn't open the backup's settings."
        exit 2
      rescue Backups::Error, Backups::SettingsCrypto::Error, Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
        warn "FAIL #{e.message}"
        exit 1
      end

      # Progress goes to stderr; stdout gets only the id of the backup downloaded.
      task pull: :environment do
        into = ENV["PULL_INTO"].presence || Backups.path || abort("FAIL set PULL_INTO to a backup folder")
        id = Backups::Offsite::Pull.new(root: into, id: ENV["BACKUP_ID"], log: ->(message) { warn message }).call
        puts id
      rescue Backups::Error, Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
        warn "FAIL #{e.message}"
        exit 1
      end
    end
  end

  namespace :check do
    task offsite: :environment do
      result = Integrations::OffsiteCheck.new.call
      puts result.to_line("off-site copy")
      exit 1 unless result.ok
    end

    task backups: :environment do
      result = Integrations::BackupsCheck.new.call
      puts "#{result.ok ? 'OK  ' : 'FAIL'} backups: #{result.message}"
      exit 1 unless result.ok
    end
  end
end
