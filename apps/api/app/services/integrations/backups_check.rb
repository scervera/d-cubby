module Integrations
  # Checks that a backup can be made: the folder is there and writable, the passphrase is
  # set, and pg_dump can talk to this database.
  class BackupsCheck
    def call
      return Result.new(ok: false, message: Backups::NOT_CONFIGURED) unless Backups.configured?

      path = Backups.path
      return Result.new(ok: false, message: "The backup folder isn't there (is the disk attached?)") unless File.directory?(path)

      probe = File.join(path, ".d-cubby-check-#{SecureRandom.hex(4)}")
      File.write(probe, "ok")
      File.delete(probe)
      if Backups.passphrase.length < Backups::SettingsCrypto::MIN_PASSPHRASE_LENGTH
        return Result.new(ok: false, message: "The backup passphrase is shorter than #{Backups::SettingsCrypto::MIN_PASSPHRASE_LENGTH} characters")
      end

      client = Backups::Database.new.client_version.to_i
      server = server_version
      if server && client < server
        return Result.new(ok: false, message: "pg_dump is version #{client}, older than the database (#{server})")
      end

      Result.new(ok: true, message: "The backup folder is writable#{server ? " and pg_dump #{client} matches the database" : ''}")
    rescue Errno::EACCES, Errno::EROFS => e
      Result.new(ok: false, message: "Can't write to the backup folder: #{e.message}")
    end

    private

    # nil while the database isn't running (the installer checks before first start).
    def server_version
      ActiveRecord::Base.connection.select_value("SHOW server_version").to_i
    rescue ActiveRecord::ConnectionNotEstablished, PG::Error
      nil
    end
  end
end
