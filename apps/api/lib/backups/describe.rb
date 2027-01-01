module Backups
  # Backups and storage described for programs (dcubby backup list --json, dcubby backup
  # show --json; the Mac app reads them). Never includes a secret: storage is described by
  # its kind, bucket and host, not its keys.
  #
  # Plain Ruby (no Rails): bin/backup-tool loads it.
  module Describe
    module_function

    # One backup, as in dcubby backup list --json.
    def snapshot(snapshot, has_settings:)
      { id: snapshot.id, created_at: snapshot.created_at, app_version: snapshot.app_version,
        assets: snapshot.assets, files: snapshot.files, bytes: snapshot.bytes,
        storage_provider: snapshot.storage_provider, has_settings: has_settings }
    end

    # Where a set of settings keeps the library's files: { provider:, description: }.
    # with_folder: names the disk folder (STORAGE_HOST_PATH), which means something only on
    # this server.
    def storage(env, with_folder: true)
      provider = env["STORAGE_PROVIDER"].to_s == "s3" ? "s3" : "local"
      { provider: provider, description: storage_description(env, provider, with_folder) }
    end

    # The same storage: the kind, and for a bucket its endpoint and name.
    def same_storage?(a, b) = identity(a) == identity(b)

    def identity(env)
      return [ "local" ] unless env["STORAGE_PROVIDER"].to_s == "s3"

      [ "s3", env["S3_ENDPOINT"].to_s, env["S3_BUCKET"].to_s ]
    end

    # dcubby backup show --json. settings_env: the backup's settings, when they were opened.
    def show(snapshot, has_settings:, this_server:, settings_env: nil)
      result = { backup: snapshot(snapshot, has_settings: has_settings), this_server: { storage: storage(this_server) } }
      if settings_env
        result[:settings] = { opened: true, storage: storage(settings_env, with_folder: false),
                              same_storage: same_storage?(settings_env, this_server) }
      end
      result
    end

    # The settings a backup saved (Backups::SettingsFile's KEY='value' lines), as a Hash.
    def parse_settings(text)
      text.each_line.with_object({}) do |line, env|
        key, value = line.chomp.split("=", 2)
        next unless value && key.match?(/\A[A-Z][A-Z0-9_]*\z/)

        env[key] = value.delete_prefix("'").delete_suffix("'")
      end
    end

    def storage_description(env, provider, with_folder)
      if provider == "s3"
        # Without the user name and password an endpoint may hold (https://key:secret@host).
        host = env["S3_ENDPOINT"].to_s.sub(%r{\A[a-z]+://}i, "").sub(/\A.*@/, "").split("/").first.to_s
        bucket = env["S3_BUCKET"].to_s.empty? ? "?" : env["S3_BUCKET"]
        host.empty? ? "bucket #{bucket} on AWS S3" : "bucket #{bucket} at #{host}"
      elsif with_folder && !env["STORAGE_HOST_PATH"].to_s.empty?
        "the server's disk (#{env['STORAGE_HOST_PATH']})"
      else
        "the server's disk"
      end
    end
  end
end
