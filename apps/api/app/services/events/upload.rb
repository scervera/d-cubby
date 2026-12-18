module Events
  # The part of a submission's file that has arrived so far (see Dam::PieceFile).
  class Upload < Dam::PieceFile
    MAX_CHUNK = 8.megabytes

    def self.root = Pathname(ENV.fetch("EVENT_UPLOADS_PATH") { Rails.root.join("storage/event_uploads").to_s })

    def initialize(submission)
      super(self.class.root.join("#{submission.id}.part"), byte_size: submission.byte_size, max_piece: MAX_CHUNK)
    end
  end
end
