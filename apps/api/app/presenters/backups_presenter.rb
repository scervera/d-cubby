# Settings → Backups. Never includes the passphrase, only whether one is set.
module BackupsPresenter
  module_function

  RUNS_SHOWN = 10

  def call(org)
    folder = Backups.path
    {
      configured: Backups.configured?,
      folder: ENV["BACKUP_HOST_PATH"].presence || folder,
      passphrase_set: Backups.passphrase.present?,
      schedule: { hour: org.backup_hour, keep: org.backup_keep },
      next_run_at: BackupSchedulerJob.next_run_at(org)&.iso8601,
      running: BackupRun.running?,
      last_success: run(BackupRun.succeeded.recent.first),
      offsite: offsite,
      runs: BackupRun.recent.limit(RUNS_SHOWN).includes(:requested_by).map { |r| run(r) },
      **snapshots(folder)
    }
  end

  def run(record)
    return unless record

    record.slice(:id, :status, :trigger, :snapshot_id, :assets_count, :files_count, :files_copied, :bytes_copied,
                 :total_bytes, :missing_count, :mismatched_count, :pruned_count, :error,
                 :offsite_status, :offsite_error, :offsite_files_copied, :offsite_bytes_copied)
          .merge(started_at: record.started_at.iso8601, finished_at: record.finished_at&.iso8601,
                 requested_by: record.requested_by&.name)
  end

  # The off-site copy: where it goes (no keys), and the last backup copied there.
  def offsite
    configured = Backups::Offsite.configured?
    last = BackupRun.where(offsite_status: "succeeded").recent.first if configured
    { configured: configured, location: (Backups::Offsite.location if configured),
      last_copied_at: last&.offsite_finished_at&.iso8601, last_snapshot_id: last&.snapshot_id }
  end

  # The backups in the folder (they outlive the history: a restore clears it).
  def snapshots(folder)
    return { snapshots: [], folder_error: nil } unless folder
    return { snapshots: [], folder_error: "The backup folder isn't there (is the disk attached?)" } unless File.directory?(folder)

    list = Backups::Catalog.new(folder).snapshots.map do |s|
      { id: s.id, created_at: s.created_at, app_version: s.app_version, assets: s.assets, files: s.files, bytes: s.bytes }
    end
    { snapshots: list, folder_error: nil }
  rescue SystemCallError => e
    { snapshots: [], folder_error: "Can't read the backup folder: #{e.message}" }
  end
end
