module Integrations
  # Writes, lists, reads back and deletes a small object in the off-site bucket, under its
  # prefix: the permissions an off-site copy needs.
  class OffsiteCheck
    def call
      return Result.new(ok: false, message: Backups::Offsite::NOT_CONFIGURED) unless Backups::Offsite.configured?

      store = Backups::Offsite.store
      key = "d-cubby-check/#{SecureRandom.hex(8)}"
      data = "d-cubby off-site check #{Time.current.iso8601}"
      store.write(key, data)
      listed = store.list("d-cubby-check/").key?(key)
      read = store.read(key)
      store.delete([ key ])
      return Result.new(ok: false, message: "Read back different data than was written") unless read == data
      return Result.new(ok: false, message: "Wrote a test object but couldn't list it (the key needs permission to list the bucket)") unless listed

      Result.new(ok: true, message: "Wrote, listed, read and deleted a test object in #{Backups::Offsite.location}")
    rescue Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
      Result.new(ok: false, message: "#{Backups::Offsite.location}: #{e.message.presence || e.class.name.demodulize}")
    end
  end
end
