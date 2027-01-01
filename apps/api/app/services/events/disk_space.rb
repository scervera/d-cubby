module Events
  # Keeps guests from filling the server's disk. Their files arrive in Events::Upload.root,
  # on the storage volume, and with files stored on this server an approved file stays
  # there too. A new file is refused while it, the files still arriving and a reserve
  # (EVENT_MIN_FREE_GB, 10 GB by default) don't fit.
  module DiskSpace
    module_function

    def reserve_bytes = (ENV["EVENT_MIN_FREE_GB"].presence || 10).to_f.gigabytes

    def room_for?(byte_size)
      Upload.root.mkpath
      free = FreeSpace.bytes(Upload.root)
      # Unknown: better to take the file than to refuse every guest.
      return true if free.nil?

      # Each file is on the disk twice for a moment: as it arrived, and stored.
      copies = Integrations.storage_provider == "s3" ? 1 : 2
      needed = (byte_size + EventSubmission.uploading.sum(:byte_size)) * copies + reserve_bytes
      return true if free >= needed

      Rails.logger.error "Events: refused a guest's file, the disk is nearly full (#{free} bytes free, #{needed} needed)"
      false
    end
  end
end
