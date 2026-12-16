module Events
  # The part of a submission's file that has arrived so far. Pieces are appended in order, so
  # the size on disk is where the device resumes. The folder is in the storage volume, which
  # the api and worker containers share (also when finished files go to S3).
  class Upload
    MAX_CHUNK = 8.megabytes

    def self.root = Pathname(ENV.fetch("EVENT_UPLOADS_PATH") { Rails.root.join("storage/event_uploads").to_s })

    def initialize(submission)
      @submission = submission
    end

    def path = self.class.root.join("#{@submission.id}.part")

    def received_bytes = path.size? || 0

    # Appends a piece that starts at offset. Returns :ok, :conflict (offset isn't where the
    # file ends; ask for received_bytes and go on from there) or :too_large. A piece cut off
    # on the way keeps what arrived.
    def append(io, offset:)
      path.dirname.mkpath
      File.open(path, File::RDWR | File::CREAT | File::BINARY, 0o600) do |file|
        file.flock(File::LOCK_EX)
        return :conflict unless file.size == offset

        limit = [ MAX_CHUNK, @submission.byte_size - offset ].min
        file.seek(offset)
        copied = IO.copy_stream(io, file, limit + 1)
        if copied > limit
          file.truncate(offset)
          return :too_large
        end
      end
      :ok
    end

    def complete? = received_bytes == @submission.byte_size

    def delete = FileUtils.rm_f(path)
  end
end
