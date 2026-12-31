require "digest"

module Backups
  # Puts a backup back: replaces the database with the backup's, then copies back every
  # stored file that the restored database needs and the storage doesn't have. Files already
  # in storage are left as they are, and nothing is deleted from storage.
  #
  # With migrate_storage, the library moves into this server's storage: every stored file is
  # recorded as being in it (Active Storage keeps the storage each file is in, as
  # service_name: "local" or "s3"), and copied into it from the backup folder. That moves a
  # library from this server's disk to a bucket, from a bucket to the disk, or from one
  # bucket to another (another vendor's included). The old storage isn't changed.
  #
  # Run with the api and worker stopped (dcubby restore does that), in a one-off container
  # with the backup folder mounted. The settings (.env) are restored by install.sh, before
  # this runs, because they decide where files go.
  class Restore
    Result = Struct.new(:snapshot, :files_restored, :files_present, :missing, :files_moved, keyword_init: true)

    def initialize(source:, id: "latest", migrate_storage: false, log: nil)
      @catalog = Catalog.new(source)
      @id = id
      @migrate_storage = migrate_storage
      @log = log || ->(_message) { }
    end

    def snapshot
      @snapshot ||= @catalog.find(@id)
    rescue Catalog::Error => e
      raise Error, e.message
    end

    def call
      check!
      check_storage!
      restore_database
      moved = @migrate_storage ? move_to_this_storage : 0
      restore_files.then { |files| Result.new(snapshot: snapshot, files_moved: moved, **files) }
    end

    # Refuses a backup this version can't read: one made by a newer D-cubby, or one whose
    # database dump doesn't match its checksum.
    def check!
      newest = ActiveRecord::Base.connection_pool.migration_context.migrations.map(&:version).max.to_i
      if snapshot.schema_version > newest
        raise Error, "Backup #{snapshot.id} was made by D-cubby #{snapshot.app_version}, which is newer than this " \
                     "server (#{DCubby::VERSION}). Upgrade first: dcubby upgrade"
      end

      dump = snapshot.path("database.dump")
      raise Error, "Backup #{snapshot.id} has no database dump" unless File.file?(dump)

      expected = snapshot.manifest.dig("database", "sha256")
      return if expected.blank? || Digest::SHA256.file(dump).hexdigest == expected

      raise Error, "Backup #{snapshot.id}'s database dump is damaged (its checksum doesn't match). Choose another backup."
    end

    # Refuses to put a library back into another kind of storage than the one its files were
    # in, unless it's moving there: the files would go back to the old kind (the disk, say,
    # while this server keeps its files in a bucket). Backups don't say which bucket, so a
    # move between two buckets isn't caught here; install.sh compares the settings.
    def check_storage!
      return if @migrate_storage

      theirs = snapshot.storage_provider
      ours = Integrations.storage_provider
      return if theirs.blank? || theirs == ours

      raise Error, "Backup #{snapshot.id} kept its files in #{Backups.storage_name(theirs)}, and this server keeps " \
                   "them in #{Backups.storage_name(ours)}. To move the library into this server's storage, " \
                   "restore with --migrate-storage."
    end

    def restore_database(database: nil)
      @log.call("Restoring the database from backup #{snapshot.id}…")
      db = Database.new
      disconnect
      db.restore(snapshot.path("database.dump"), database: database || db.name)
    ensure
      disconnect
    end

    # Records every stored file as being in this server's storage. Returns how many weren't.
    def move_to_this_storage
      name = ActiveStorage::Blob.service.name.to_s
      ActiveStorage::Blob.reset_column_information
      moved = ActiveStorage::Blob.where.not(service_name: name).update_all(service_name: name)
      @log.call("Moving the library into #{Backups.storage_name(Integrations.storage_provider)} " \
                "(#{moved} files were kept in other storage)…")
      moved
    end

    def restore_files
      @log.call("Restoring stored files…")
      result = { files_restored: 0, files_present: 0, missing: [] }
      ActiveStorage::Blob.reset_column_information
      ActiveStorage::Blob.find_each do |blob|
        if blob.service.exist?(blob.key)
          result[:files_present] += 1
          next
        end

        source = @catalog.file_path(blob.key)
        unless File.file?(source)
          result[:missing] << blob.key
          next
        end

        File.open(source, "rb") { |file| blob.service.upload(blob.key, file, checksum: md5_checksum(blob)) }
        result[:files_restored] += 1
        @log.call("  #{result[:files_restored]} files restored…") if (result[:files_restored] % 500).zero?
      end
      result
    end

    private

    # Closes this process's connections, so nothing holds the database being replaced, and
    # so the next query connects to the restored one.
    def disconnect = ActiveRecord::Base.connection_handler.connection_pool_list.each(&:disconnect!)

    # Disk and S3 check uploads against an MD5 checksum; others are skipped.
    def md5_checksum(blob) = blob.checksum.to_s.length == 24 ? blob.checksum : nil
  end
end
