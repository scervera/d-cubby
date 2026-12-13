# Backups (see app/services/backups.rb). Usually run through the dcubby command:
#   bin/rails d_cubby:backup:run                          make a backup now (dcubby backup)
#   RESTORE_FROM=/restore BACKUP_ID=20261213-020000 \
#     bin/rails d_cubby:backup:restore                    put one back (dcubby restore);
#                                                         CHECK_ONLY=1: only check it can be restored
#   bin/rails d_cubby:check:backups                       check the folder and tools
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
      puts "     The settings in it are encrypted with your backup passphrase: keep the passphrase safe, away from this server."
    rescue Backups::Error => e
      warn "FAIL #{e.message}"
      exit 1
    end

    task restore: :environment do
      source = ENV["RESTORE_FROM"].presence || Backups.path || abort("FAIL set RESTORE_FROM to the backup folder")
      restore = Backups::Restore.new(source: source, id: ENV["BACKUP_ID"], log: ->(message) { puts message })
      if ENV["CHECK_ONLY"].present?
        restore.check!
        next puts("OK   backup #{restore.snapshot.id} can be restored on this server")
      end

      result = restore.call
      puts "OK   restored backup #{result.snapshot.id} (made #{result.snapshot.created_at} by D-cubby #{result.snapshot.app_version}): " \
           "#{result.files_restored} files copied back, #{result.files_present} already in storage"
      if result.missing.any?
        warn "WARN #{result.missing.size} file(s) the database needs aren't in the backup folder: #{result.missing.first(5).join(', ')}"
      end
    rescue Backups::Error => e
      warn "FAIL #{e.message}"
      exit 1
    end
  end

  namespace :check do
    task backups: :environment do
      result = Integrations::BackupsCheck.new.call
      puts "#{result.ok ? 'OK  ' : 'FAIL'} backups: #{result.message}"
      exit 1 unless result.ok
    end
  end
end
