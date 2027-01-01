# Daily: removes rejected submissions that are due and uploads nobody finished, gives up on
# files stuck in processing, erases guests' contact details once their event has been closed
# for the retention days, and removes unconfirmed signups and old code counts.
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
    # A job that died with its process is run again by the queue; this is the last resort.
    EventSubmission.processing.where(updated_at: ..1.day.ago).find_each { |submission| EventSubmissionJob.fail_with(submission, "not_processed") }
    Events::ContactRetention.erase_due
    EventSignup.where(confirmed_at: nil, updated_at: ..1.day.ago).delete_all
    EventCodeSend.where(created_at: ..CODE_SENDS_KEPT.ago).delete_all
  end
end
