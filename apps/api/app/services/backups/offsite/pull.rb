require "fileutils"

module Backups
  module Offsite
    # Downloads a backup from the bucket into a backup folder, so it can be restored from
    # there (Backups::Restore): its own files, then every stored file it needs that the
    # folder doesn't have. It's downloaded into snapshots/<id>.partial and renamed when
    # complete, like a backup being made. Holds the folder's lock.
    class Pull
      def initialize(root:, id: "latest", store: Offsite.store, log: nil)
        @catalog = Catalog.new(root)
        @id = id
        @store = store
        @log = log || ->(_message) { }
      end

      # Returns the id of the backup downloaded.
      def call
        raise Error, "The backup folder #{@catalog.root} doesn't exist (is the disk attached?)" unless File.directory?(@catalog.root)

        FileUtils.mkdir_p(@catalog.snapshots_dir)
        Lock.hold(@catalog.root) do
          snapshot = find
          dir = File.join(@catalog.snapshots_dir, snapshot.id)
          download_snapshot(snapshot, dir) unless File.file?(File.join(dir, "manifest.json"))
          download_files(File.join(dir, "files.txt"))
          snapshot.id
        end
      rescue Errno::EACCES, Errno::EROFS => e
        raise Error, "Can't write to the backup folder #{@catalog.root}: #{e.message}"
      end

      private

      def find
        list = Offsite.snapshots(@store)
        raise Error, "There are no backups off-site (#{Offsite.location})." if list.empty?
        return list.first if @id.blank? || @id == "latest"

        list.find { |s| s.id == @id } || raise(Error, "There's no backup #{@id} off-site. See: dcubby backup list --offsite")
      end

      def download_snapshot(snapshot, dir)
        @log.call("Downloading backup #{snapshot.id} from #{Offsite.location}…")
        partial = dir + Catalog::PARTIAL
        FileUtils.rm_rf(partial)
        FileUtils.mkdir_p(partial)
        names = Offsite.snapshot_keys(@store.list("snapshots/#{snapshot.id}/"))[snapshot.id]
        (names - [ "manifest.json" ]).each { |name| @store.download("snapshots/#{snapshot.id}/#{name}", File.join(partial, name)) }
        @store.download("snapshots/#{snapshot.id}/manifest.json", File.join(partial, "manifest.json"))
        FileUtils.rm_rf(dir)
        File.rename(partial, dir)
      rescue StandardError
        FileUtils.rm_rf(partial) if partial
        raise
      end

      def download_files(list)
        return unless File.file?(list)

        remote = @store.list("files/")
        downloaded = 0
        File.foreach(list) do |line|
          key = line.chomp
          remote_key = "files/#{key[0, 2]}/#{key[2, 2]}/#{key}"
          size = remote[remote_key] or next
          local = @catalog.file_path(key)
          next if File.file?(local) && File.size(local) == size

          FileUtils.mkdir_p(File.dirname(local))
          temp = "#{local}.tmp-#{Process.pid}"
          begin
            @store.download(remote_key, temp)
            File.rename(temp, local)
          ensure
            FileUtils.rm_f(temp)
          end
          downloaded += 1
          @log.call("  #{downloaded} files downloaded…") if (downloaded % 500).zero?
        end
        @log.call("Downloaded #{downloaded} stored file(s) the backup folder didn't have")
      end
    end
  end
end
