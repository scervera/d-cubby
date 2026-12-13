require "digest"
require "fileutils"

module Backups
  # Makes one backup in the backup folder (layout: Backups::Catalog):
  #   1. the database (pg_dump);
  #   2. the settings (.env), encrypted with the backup passphrase;
  #   3. every stored file not already in the folder, checked against its checksum.
  # The database goes first. A file deleted between steps 1 and 3 would be missing from the
  # backup, but assets wait in the trash for the organization's retention days before their
  # files are deleted, so that window is covered.
  #
  # The backup is made in snapshots/<id>.partial and renamed when it's complete, so a
  # failed backup never looks like a finished one.
  class Create
    Result = Struct.new(:snapshot, :copied, :already_there, :bytes_copied, :missing, :mismatched, keyword_init: true)

    def initialize(root: Backups.path, passphrase: Backups.passphrase, log: nil)
      @root = root
      @passphrase = passphrase
      @log = log || ->(_message) { }
    end

    def call
      raise NotConfigured, NOT_CONFIGURED if @root.blank? || @passphrase.blank?
      raise Error, "The backup folder #{@root} doesn't exist (is the disk attached?)" unless File.directory?(@root)

      catalog = Catalog.new(@root)
      FileUtils.mkdir_p(catalog.snapshots_dir)
      with_lock(catalog) do
        remove_partials(catalog)
        make(catalog)
      end
    rescue Errno::EACCES, Errno::EROFS => e
      raise Error, "Can't write to the backup folder #{@root}: #{e.message}"
    end

    private

    def make(catalog)
      started = Time.current
      id = next_id(catalog, started)
      dir = File.join(catalog.snapshots_dir, id + Catalog::PARTIAL)
      FileUtils.mkdir_p(dir)

      @log.call("Backing up the database…")
      database = dump_database(dir)
      @log.call("Saving the settings (encrypted with your backup passphrase)…")
      settings = save_settings(dir, started)
      @log.call("Backing up stored files…")
      files = copy_files(catalog, dir)

      manifest = {
        format: Catalog::FORMAT, version: Catalog::VERSION, id: id,
        created_at: started.utc.iso8601, finished_at: Time.current.utc.iso8601,
        app_version: DCubby::VERSION, dam_version: Dam::VERSION,
        schema_version: ActiveRecord::Base.connection_pool.migration_context.current_version,
        storage_provider: Integrations.storage_provider,
        counts: { assets: Dam::Asset.unscoped.count, users: User.count },
        database: database, settings: settings,
        files: files.except(:missing_keys, :mismatched_keys).merge(missing: files[:missing_keys], mismatched: files[:mismatched_keys])
      }
      File.write(File.join(dir, "manifest.json"), JSON.pretty_generate(manifest) + "\n")
      File.rename(dir, File.join(catalog.snapshots_dir, id))
      write_readme(catalog)

      Result.new(snapshot: catalog.find(id), copied: files[:copied], already_there: files[:already_there],
                 bytes_copied: files[:bytes_copied], missing: files[:missing_keys], mismatched: files[:mismatched_keys])
    rescue StandardError
      FileUtils.rm_rf(dir) if dir
      raise
    end

    def dump_database(dir)
      path = File.join(dir, "database.dump")
      Database.new.dump(path)
      { file: "database.dump", bytes: File.size(path), sha256: Digest::SHA256.file(path).hexdigest }
    end

    def save_settings(dir, time)
      File.write(File.join(dir, "settings.env.enc"), SettingsCrypto.encrypt(SettingsFile.render(ENV, time: time), @passphrase))
      { file: "settings.env.enc", encrypted: true }
    end

    # Copies each stored file the folder doesn't have yet. A key's file never changes, so a
    # file already there with the right size is the same file.
    def copy_files(catalog, dir)
      stats = { count: 0, bytes: 0, copied: 0, already_there: 0, bytes_copied: 0, missing_keys: [], mismatched_keys: [] }
      File.open(File.join(dir, "files.txt"), "w") do |list|
        ActiveStorage::Blob.find_each do |blob|
          stats[:count] += 1
          stats[:bytes] += blob.byte_size.to_i
          list.puts(blob.key)
          destination = catalog.file_path(blob.key)
          if File.file?(destination) && File.size(destination) == blob.byte_size
            stats[:already_there] += 1
            next
          end

          begin
            stats[:mismatched_keys] << blob.key unless copy_blob(blob, destination)
            stats[:copied] += 1
            stats[:bytes_copied] += blob.byte_size.to_i
          rescue ActiveStorage::FileNotFoundError
            stats[:missing_keys] << blob.key
          end
          @log.call("  #{stats[:copied]} files copied…") if (stats[:copied] % 500).zero? && stats[:copied].positive?
        end
      end
      stats
    end

    # Streams the file into place and returns whether it matched the blob's checksum. A
    # mismatch is still kept (it's the only copy there is) and reported.
    def copy_blob(blob, destination)
      FileUtils.mkdir_p(File.dirname(destination))
      temp = "#{destination}.tmp-#{Process.pid}"
      digest = checksum_digest(blob.checksum)
      File.open(temp, "wb") do |file|
        blob.service.download(blob.key) do |chunk|
          digest&.update(chunk)
          file.write(chunk)
        end
      end
      File.rename(temp, destination)
      digest.nil? || digest.base64digest == blob.checksum
    ensure
      FileUtils.rm_f(temp) if temp && File.exist?(temp)
    end

    # Active Storage checksums are base64 MD5 (24 characters) or SHA-256 (44).
    def checksum_digest(checksum)
      case checksum.to_s.length
      when 24 then Digest::MD5.new
      when 44 then Digest::SHA256.new
      end
    end

    def next_id(catalog, time)
      id = time.utc.strftime("%Y%m%d-%H%M%S")
      id = (time += 1).utc.strftime("%Y%m%d-%H%M%S") while File.exist?(File.join(catalog.snapshots_dir, id))
      id
    end

    # Holding the lock means no other backup is running, so any .partial is left from one
    # that stopped.
    def remove_partials(catalog)
      Dir.glob(File.join(catalog.snapshots_dir, "*#{Catalog::PARTIAL}")).each { |dir| FileUtils.rm_rf(dir) }
    end

    def with_lock(catalog)
      File.open(File.join(catalog.root, ".lock"), File::RDWR | File::CREAT, 0o644) do |lock|
        raise AlreadyRunning, "Another backup is running in #{@root}." unless lock.flock(File::LOCK_EX | File::LOCK_NB)

        yield
      end
    end

    def write_readme(catalog)
      path = File.join(catalog.root, "README.txt")
      File.write(path, README) unless File.exist?(path)
    end

    README = <<~TEXT.freeze
      D-cubby backups
      ===============

      This folder holds backups of a D-cubby server: its database, its stored files and its
      settings. Don't change or delete anything in it by hand.

        snapshots/<date-time>/   one backup each (the time is UTC)
        files/                   the stored files, shared by every backup

      To restore, on a server with D-cubby installed:

        dcubby backup list --from /path/to/this/folder
        dcubby restore --from /path/to/this/folder

      The settings in each backup (settings.env.enc) are encrypted with the backup passphrase
      chosen when backups were set up. Without that passphrase the settings can't be opened,
      by you or by anyone else: there is no reset. The library itself (database and files)
      can still be restored without it, but the settings (email, storage, AI, license) would
      have to be entered again.
    TEXT
  end
end
