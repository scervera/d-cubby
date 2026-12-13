# Runs every hour (config/recurring.yml). Starts the day's backup in the organization's
# backup hour (UTC), unless backups aren't set up or one has already started that hour.
class BackupSchedulerJob < ApplicationJob
  queue_as :default

  def perform(now = Time.current)
    org = Organization.current
    return unless org&.backup_hour && Backups.configured?
    return unless now.utc.hour == org.backup_hour
    return if BackupRun.where(trigger: "scheduled", started_at: now.utc.beginning_of_hour..).exists?

    BackupJob.perform_later("scheduled")
  end

  # When the next scheduled backup starts (or nil).
  def self.next_run_at(org = Organization.current, now = Time.current)
    return unless org&.backup_hour && Backups.configured?

    at = now.utc.change(hour: org.backup_hour, min: 0)
    at > now ? at : at + 1.day
  end
end
