# Turns a finished upload into a submission that can be reviewed: checks what the file really
# is, stores it, and makes a preview.
class EventSubmissionJob < ApplicationJob
  PREVIEW_SIZE = 1280

  discard_on ActiveRecord::RecordNotFound

  def perform(submission_id)
    submission = EventSubmission.find(submission_id)
    return unless submission.processing?

    path = submission.upload.path
    return fail_with(submission, "The upload was lost. Send the file again.") unless submission.upload.complete?

    # From the contents alone: the name and the type the device gave prove nothing.
    type = path.open("rb") { |io| Marcel::MimeType.for(io) }
    unless type.in?(EventSubmission.accepted_types)
      return fail_with(submission, "This kind of file can't be added. Send photos or videos.")
    end

    path.open("rb") { |io| submission.file.attach(io: io, filename: submission.filename, content_type: type, identify: false) }
    attach_preview(submission, path, type)
    submission.update!(status: "pending", content_type: type)
    submission.upload.delete
  end

  private

  def fail_with(submission, message)
    submission.update!(status: "failed", error: message)
    submission.upload.delete
  end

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
