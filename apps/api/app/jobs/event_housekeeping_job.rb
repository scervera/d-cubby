# Daily: removes rejected submissions that are due, uploads nobody finished, signups that
# were never confirmed, and old code counts.
class EventHousekeepingJob < ApplicationJob
  ABANDONED_AFTER = 3.days
  # Longer than the longest window in Events::CodeLimits.
  CODE_SENDS_KEPT = 2.days

  def perform
    EventSubmission.purge_due.find_each(&:destroy!)
    EventSubmission.where(status: %w[uploading failed], updated_at: ..ABANDONED_AFTER.ago).find_each do |submission|
      # updated_at doesn't move while pieces arrive; the file's time does.
      next if submission.upload.path.exist? && submission.upload.path.mtime > ABANDONED_AFTER.ago

      submission.destroy!
    end
    EventSignup.where(confirmed_at: nil, updated_at: ..1.day.ago).delete_all
    EventCodeSend.where(created_at: ..CODE_SENDS_KEPT.ago).delete_all
  end
end
