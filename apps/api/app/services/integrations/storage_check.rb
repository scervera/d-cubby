module Integrations
  # Writes, reads back and deletes a small object in the configured Active Storage service.
  class StorageCheck
    def call
      service = ActiveStorage::Blob.service
      key = "d-cubby-check/#{SecureRandom.hex(8)}"
      data = "d-cubby storage check #{Time.current.iso8601}"
      service.upload(key, StringIO.new(data), checksum: OpenSSL::Digest::MD5.base64digest(data))
      read = service.download(key)
      service.delete(key)
      return Result.new(ok: false, message: "Read back different data than was written") unless read == data

      Result.new(ok: true, message: "Wrote, read and deleted a test object (#{Integrations.storage_provider}).#{uploads_note}")
    end

    private

    # With S3: whether browsers upload straight to the bucket, and if not, how to turn it on.
    # Uploads work either way, so this never fails the check.
    def uploads_note
      return "" unless Integrations.storage_provider == "s3"

      BucketUploads.forget
      result = BucketUploads.check
      return " Browsers upload straight to the bucket." if result.ok

      note = " Uploads go through this server: #{result.reason}"
      return note unless result.reason.to_s.include?("CORS")

      "#{note} To send them straight to the bucket, add this CORS rule to it:\n#{BucketUploads.cors_rule}"
    end
  end
end
