# Turns a finished upload into a submission that can be reviewed: checks what the file really
# is, stores it, and makes a preview.
class EventSubmissionJob < ApplicationJob
  PREVIEW_SIZE = 1280

  # Errors such as storage being out of reach are tried again. After the last try the guest is
  # told to send the file again, so it doesn't wait in "processing" for ever.
  retry_on StandardError, wait: :polynomially_longer, attempts: 5 do |job, error|
    Rails.logger.error "Event submission #{job.arguments.first}: not processed (#{error.class}: #{error.message})"
    submission = EventSubmission.find_by(id: job.arguments.first)
    fail_with(submission, "not_processed") if submission&.processing?
  end
  # After retry_on, so that it is checked first.
  discard_on ActiveRecord::RecordNotFound

  # error is a code the guest page translates: not_media can't be sent again, not_processed can.
  def self.fail_with(submission, error)
    submission.update!(status: "failed", error: error)
    submission.upload.delete
  end

  def perform(submission_id)
    submission = EventSubmission.find(submission_id)
    return unless submission.processing?

    path = submission.upload.path
    return self.class.fail_with(submission, "not_processed") unless submission.upload.complete?

    # From the contents alone: the name and the type the device gave prove nothing.
    type = path.open("rb") { |io| Marcel::MimeType.for(io) }
    unless type.in?(EventSubmission.accepted_types)
      return self.class.fail_with(submission, "not_media")
    end

    path.open("rb") { |io| submission.file.attach(io: io, filename: submission.filename, content_type: type, identify: false) }
    attach_preview(submission, path, type)
    submission.update!(status: "pending", content_type: type)
    submission.upload.delete
  end

  private

  # A submission without a preview can still be reviewed, from the original.
  def attach_preview(submission, path, type)
    Tempfile.create([ "event-preview", ".jpg" ]) do |jpeg|
      source = type.start_with?("video/") ? video_frame(path, jpeg.path) : path.to_s
      processed = ImageProcessing::Vips.source(source).resize_to_limit(PREVIEW_SIZE, PREVIEW_SIZE)
                                       .convert("jpg").saver(strip: true, background: 255).call
      submission.preview.attach(io: processed, filename: "preview.jpg", content_type: "image/jpeg", identify: false)
    ensure
      processed&.close!
    end
  rescue StandardError => e
    Rails.logger.warn "Event submission #{submission.id}: no preview (#{e.class}: #{e.message})"
  end

  def video_frame(path, target)
    require "streamio-ffmpeg"

    movie = FFMPEG::Movie.new(path.to_s)
    movie.screenshot(target, seek_time: [ 1.0, movie.duration.to_f * 0.1 ].min)
    target
  end
end
