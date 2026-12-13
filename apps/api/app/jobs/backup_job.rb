# Makes one backup (Backups::Run): from the schedule, or "Back up now" in Settings → Backups.
class BackupJob < ApplicationJob
  queue_as :backups

  # run_id: a BackupRun made when the backup was asked for, so Settings → Backups shows it
  # at once (otherwise the run is recorded when the backup starts).
  def perform(trigger = "scheduled", requested_by_id = nil, run_id = nil)
    run = BackupRun.find_by(id: run_id, status: "running") if run_id
    unless Backups.configured?
      run&.update!(status: "failed", finished_at: Time.current, error: Backups::NOT_CONFIGURED)
      return
    end

    Backups::Run.call(trigger: trigger, requested_by: User.find_by(id: requested_by_id), run: run)
  rescue Backups::AlreadyRunning
    Rails.logger.info("Backup skipped: another backup is running")
  end
end
