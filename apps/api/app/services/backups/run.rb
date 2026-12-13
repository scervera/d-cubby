module Backups
  # Makes a backup and keeps its history: records a BackupRun, makes the backup
  # (Backups::Create), copies it off-site when that's set up (Backups::Offsite::Push),
  # removes the backups beyond the organization's "keep" count (Backups::Prune), and emails
  # the owner and admins when the backup or its off-site copy fails.
  #
  # Used by BackupJob (scheduled, and "Back up now" in Settings → Backups) and by
  # bin/rails d_cubby:backup:run (dcubby backup).
  class Run
    def self.call(...) = new(...).call

    def initialize(trigger:, requested_by: nil, run: nil, log: nil)
      @trigger = trigger
      @requested_by = requested_by
      @run = run
      @log = log || ->(_message) { }
    end

    # Returns the BackupRun. Raises nothing for a failed backup (the run says why), except
    # when another backup is already running: then nothing is recorded.
    def call
      run = @run || BackupRun.create!(trigger: @trigger, requested_by: @requested_by, started_at: Time.current, status: "running")
      result = Create.new(log: @log).call
      offsite = push(result.snapshot.id)
      pruned = prune
      finish(run, result, pruned, offsite)
    rescue AlreadyRunning
      run&.destroy
      raise
    rescue StandardError => e
      fail(run, e)
    end

    private

    def keep = Organization.current&.backup_keep || 14

    # The backup is made either way: a failed off-site copy is recorded on the run and
    # emailed, and the next backup copies everything the bucket is missing.
    def push(snapshot_id)
      return unless Offsite.configured?

      result = Offsite::Push.new(root: Backups.path, snapshot_id: snapshot_id, keep: keep, log: @log).call
      { offsite_status: "succeeded", offsite_files_copied: result.copied, offsite_bytes_copied: result.bytes_copied,
        offsite_finished_at: Time.current }
    rescue StandardError => e
      message = e.is_a?(Error) ? e.message : "#{e.class}: #{e.message}"
      Rails.logger.error("Off-site copy failed: #{message}")
      @log.call("The off-site copy failed: #{message}")
      { offsite_status: "failed", offsite_error: message, offsite_finished_at: Time.current }
    end

    def prune
      Prune.new(root: Backups.path, keep: keep, log: @log).call
    rescue StandardError => e
      # The backup itself worked; old ones stay until the next run tries again.
      Rails.logger.error("Backup pruning failed: #{e.class}: #{e.message}")
      @log.call("Couldn't remove old backups: #{e.message}")
      []
    end

    def finish(run, result, pruned, offsite)
      snapshot = result.snapshot
      run.update!(status: "succeeded", finished_at: Time.current, snapshot_id: snapshot.id,
                  assets_count: snapshot.assets, files_count: snapshot.files, files_copied: result.copied,
                  bytes_copied: result.bytes_copied, total_bytes: snapshot.bytes,
                  missing_count: result.missing.size, mismatched_count: result.mismatched.size, pruned_count: pruned.size,
                  **offsite.to_h)
      mark_interrupted(run)
      BackupMailer.offsite_failed(run).deliver_later if run.offsite_status == "failed" && Integrations.smtp_enabled?
      run
    end

    # This run held the folder's lock, so any earlier run still "running" was cut off.
    def mark_interrupted(run)
      BackupRun.where(status: "running").where.not(id: run.id).where(started_at: ...run.started_at)
               .update_all(status: "failed", finished_at: Time.current, updated_at: Time.current,
                           error: "Stopped before it finished (D-cubby or the server restarted).")
    end

    def fail(run, error)
      message = error.is_a?(Error) ? error.message : "#{error.class}: #{error.message}"
      Rails.logger.error("Backup failed: #{message}")
      return raise(error) unless run

      run.update!(status: "failed", finished_at: Time.current, error: message)
      BackupMailer.failed(run).deliver_later if Integrations.smtp_enabled?
      run
    end
  end
end
