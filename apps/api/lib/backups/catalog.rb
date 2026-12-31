require "json"

module Backups
  # The layout of a backup folder, and the backups in it:
  #
  #   <folder>/
  #     README.txt
  #     files/ab/cd/<key>             every stored file, by Active Storage key (shared by all
  #                                   backups: a key's file never changes, so each is copied once)
  #     snapshots/<id>/               one backup; <id> is its UTC time, 20261213-020000
  #       manifest.json               what's in it (versions, counts, sizes, checksums)
  #       database.dump               pg_dump --format=custom
  #       settings.env.enc            .env, encrypted with the backup passphrase
  #       files.txt                   the keys of the files this backup needs
  #     snapshots/<id>.partial/       a backup being made (or one that failed)
  #
  # Plain Ruby (no Rails): bin/backup-tool loads it to read backups on a server where
  # D-cubby isn't running.
  class Catalog
    FORMAT = "d-cubby-backup".freeze
    VERSION = 1
    PARTIAL = ".partial".freeze
    ID_PATTERN = /\A\d{8}-\d{6}\z/

    class Error < StandardError; end

    Snapshot = Struct.new(:id, :dir, :manifest) do
      def path(name) = File.join(dir, name)
      def created_at = manifest["created_at"]
      def app_version = manifest["app_version"]
      def schema_version = manifest["schema_version"].to_i
      def storage_provider = manifest["storage_provider"]
      def assets = manifest.dig("counts", "assets")
      def files = manifest.dig("files", "count")
      def bytes = manifest.dig("files", "bytes").to_i + manifest.dig("database", "bytes").to_i
    end

    attr_reader :root

    def initialize(root)
      @root = root
    end

    def self.file_path(root, key) = File.join(root, "files", key[0, 2], key[2, 2], key)

    def file_path(key) = self.class.file_path(root, key)

    def snapshots_dir = File.join(root, "snapshots")

    # Finished backups, newest first.
    def snapshots
      Dir.glob(File.join(snapshots_dir, "*")).filter_map do |dir|
        id = File.basename(dir)
        next unless ID_PATTERN.match?(id) && File.file?(File.join(dir, "manifest.json"))

        Snapshot.new(id, dir, read_manifest(dir))
      rescue Error
        nil
      end.sort_by(&:id).reverse
    end

    # A backup by id, or the newest for "latest" or no id. Raises Error when there is none.
    def find(id)
      list = snapshots
      raise Error, "There are no backups in #{root}." if list.empty?
      return list.first if id.nil? || id.to_s.empty? || id == "latest"

      list.find { |s| s.id == id } || raise(Error, "There's no backup #{id} in #{root}. See: dcubby backup list")
    end

    private

    def read_manifest(dir)
      manifest = JSON.parse(File.read(File.join(dir, "manifest.json")))
      raise Error, "#{dir}: not a D-cubby backup" unless manifest["format"] == FORMAT
      raise Error, "#{dir}: made by a newer D-cubby (backup format #{manifest['version']})" if manifest["version"].to_i > VERSION

      manifest
    rescue JSON::ParserError
      raise Error, "#{dir}: its manifest.json can't be read"
    end
  end
end
