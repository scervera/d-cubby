# One backup attempt (see Backups::Run). The backup itself is in the backup folder; this is
# its history, for Settings → Backups and the failure email.
class BackupRun < ApplicationRecord
  STATUSES = %w[running succeeded failed].freeze
  TRIGGERS = %w[scheduled manual cli].freeze
  OFFSITE_STATUSES = [ nil, "succeeded", "failed" ].freeze
  # A run still "running" after this long was cut off (the worker stopped mid-backup).
  STALE_AFTER = 12.hours

  belongs_to :requested_by, class_name: "User", optional: true

  validates :status, inclusion: { in: STATUSES }
  validates :trigger, inclusion: { in: TRIGGERS }
  validates :offsite_status, inclusion: { in: OFFSITE_STATUSES }

  scope :recent, -> { order(started_at: :desc) }
  scope :running, -> { where(status: "running").where(started_at: STALE_AFTER.ago..) }
  scope :succeeded, -> { where(status: "succeeded") }

  def self.running? = running.exists?

  def duration = finished_at && (finished_at - started_at)
end
