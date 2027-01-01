require "aws-sdk-s3"

module Backups
  # The off-site copy: each backup is also copied to one S3-compatible bucket (AWS S3,
  # Cloudflare R2, Backblaze B2, Wasabi, MinIO…), with the same layout as the backup folder
  # (Backups::Catalog) under a prefix:
  #
  #   <bucket>/<prefix>/files/ab/cd/<key>
  #   <bucket>/<prefix>/snapshots/<id>/{database.dump,settings.env.enc,files.txt,manifest.json}
  #
  # The backup folder stays the working copy: a backup is made there first, then copied
  # (Offsite::Push). To restore, a backup is downloaded into a backup folder (Offsite::Pull)
  # and restored from there as usual. One server per bucket and prefix.
  #
  # The settings in .env (written by dcubby backup offsite):
  #   BACKUP_OFFSITE_BUCKET, BACKUP_OFFSITE_PREFIX (default d-cubby), BACKUP_OFFSITE_ENDPOINT
  #   (empty for AWS), BACKUP_OFFSITE_REGION, BACKUP_OFFSITE_ACCESS_KEY_ID,
  #   BACKUP_OFFSITE_SECRET_ACCESS_KEY, BACKUP_OFFSITE_FORCE_PATH_STYLE
  module Offsite
    NOT_CONFIGURED = "There's no off-site copy set up. Run: dcubby backup offsite".freeze

    module_function

    def bucket = ENV["BACKUP_OFFSITE_BUCKET"].presence

    def prefix = ENV["BACKUP_OFFSITE_PREFIX"].to_s.delete_prefix("/").delete_suffix("/").presence || "d-cubby"

    def endpoint = ENV["BACKUP_OFFSITE_ENDPOINT"].presence

    def configured?
      bucket.present? && ENV["BACKUP_OFFSITE_ACCESS_KEY_ID"].present? && ENV["BACKUP_OFFSITE_SECRET_ACCESS_KEY"].present?
    end

    # Where the copies go, for people: "r2.example.com: my-bucket/d-cubby". No secrets.
    def location
      return unless bucket

      "#{endpoint ? endpoint_host : 'AWS S3'}: #{bucket}/#{prefix}"
    rescue URI::InvalidURIError
      "#{endpoint}: #{bucket}/#{prefix}"
    end

    # The endpoint's host, with its port unless it's the scheme's default (as install.sh shows it).
    def endpoint_host
      uri = URI.parse(endpoint)
      return endpoint unless uri.host

      uri.port == uri.default_port ? uri.host : "#{uri.host}:#{uri.port}"
    end

    def store
      raise NotConfigured, NOT_CONFIGURED unless configured?

      S3Store.new(
        bucket: bucket, prefix: prefix, endpoint: endpoint,
        region: ENV["BACKUP_OFFSITE_REGION"].presence || "us-east-1",
        access_key_id: ENV["BACKUP_OFFSITE_ACCESS_KEY_ID"], secret_access_key: ENV["BACKUP_OFFSITE_SECRET_ACCESS_KEY"],
        force_path_style: ENV["BACKUP_OFFSITE_FORCE_PATH_STYLE"].present? ? ENV["BACKUP_OFFSITE_FORCE_PATH_STYLE"] == "true" : endpoint.present?
      )
    end

    # The backups in the bucket, newest first, as Catalog::Snapshot (dir nil). Reads each
    # finished backup's manifest; unfinished ones (no manifest.json) are left out.
    def snapshots(store)
      ids = snapshot_keys(store.list("snapshots/")).select { |_id, names| names.include?("manifest.json") }.keys
      ids.sort.reverse.filter_map do |id|
        manifest = JSON.parse(store.read("snapshots/#{id}/manifest.json").to_s)
        next unless manifest["format"] == Catalog::FORMAT && manifest["version"].to_i <= Catalog::VERSION

        Catalog::Snapshot.new(id, nil, manifest)
      rescue JSON::ParserError
        nil
      end
    end

    # The backups in the bucket, newest first, for programs (dcubby backup list --offsite
    # --json; see Backups::Describe).
    def describe_snapshots(store)
      files = snapshot_keys(store.list("snapshots/"))
      snapshots(store).map { |s| Describe.snapshot(s, has_settings: files[s.id].include?("settings.env.enc")) }
    end

    # One backup in the bucket ("latest": the newest) for programs (dcubby backup show
    # --offsite --json). With the passphrase, also where its settings keep the files; raises
    # SettingsCrypto::WrongPassphrase when it doesn't open them.
    def describe_snapshot(store, id, passphrase: nil, this_server: ENV)
      list = snapshots(store)
      raise Error, "There are no backups in #{location}." if list.empty?

      snapshot = id.blank? || id == "latest" ? list.first : list.find { |s| s.id == id }
      raise Error, "There's no backup #{id} in #{location}." unless snapshot

      encrypted = store.read("snapshots/#{snapshot.id}/settings.env.enc")
      settings = Describe.parse_settings(SettingsCrypto.decrypt(encrypted, passphrase)) if passphrase.present? && encrypted
      Describe.show(snapshot, has_settings: encrypted.present?, this_server: this_server, settings_env: settings)
    end

    # { "20261213-020000" => ["database.dump", "manifest.json", …] } from a listing of snapshots/.
    def snapshot_keys(listing)
      listing.keys.each_with_object(Hash.new { |h, k| h[k] = [] }) do |key, ids|
        id, name = key.delete_prefix("snapshots/").split("/", 2)
        ids[id] << name if name && Catalog::ID_PATTERN.match?(id)
      end
    end

    # The bucket, through the AWS SDK. Keys are relative to the prefix.
    class S3Store
      def initialize(bucket:, prefix:, region:, access_key_id:, secret_access_key:, endpoint: nil, force_path_style: false)
        @bucket = bucket
        @prefix = prefix
        options = { region: region, access_key_id: access_key_id, secret_access_key: secret_access_key,
                    force_path_style: force_path_style,
                    # R2 and B2 reject the CRC checksums newer SDKs add by default.
                    request_checksum_calculation: "when_required", response_checksum_validation: "when_required" }
        options[:endpoint] = endpoint if endpoint
        @client = Aws::S3::Client.new(**options)
        @transfer = Aws::S3::TransferManager.new(client: @client)
      end

      # Every object under DIR (recursively): { relative key => size }.
      def list(dir)
        result = {}
        @client.list_objects_v2(bucket: @bucket, prefix: full(dir)).each_page do |page|
          page.contents.each { |object| result[object.key.delete_prefix("#{@prefix}/")] = object.size }
        end
        result
      end

      def upload(key, path) = @transfer.upload_file(path, bucket: @bucket, key: full(key))

      def download(key, path) = @transfer.download_file(path, bucket: @bucket, key: full(key))

      def write(key, data) = @client.put_object(bucket: @bucket, key: full(key), body: data)

      # nil when there's no such object.
      def read(key)
        @client.get_object(bucket: @bucket, key: full(key)).body.read
      rescue Aws::S3::Errors::NoSuchKey
        nil
      end

      def delete(keys)
        keys.each_slice(1000) do |slice|
          @client.delete_objects(bucket: @bucket, delete: { objects: slice.map { |k| { key: full(k) } }, quiet: true })
        end
      end

      private

      def full(key) = "#{@prefix}/#{key}"
    end
  end
end
