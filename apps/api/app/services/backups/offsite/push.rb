module Backups
  module Offsite
    # Copies one backup from the backup folder to the bucket: the stored files it needs that
    # the bucket doesn't have, then its own files, manifest.json last (a backup without a
    # manifest isn't finished). Then keeps the newest `keep` backups in the bucket and removes
    # the stored files none of them needs, as Backups::Prune does in the folder.
    #
    # Holds the backup folder's lock, so the folder doesn't change while it copies.
    class Push
      Result = Struct.new(:copied, :bytes_copied, :pruned, keyword_init: true)

      SNAPSHOT_FILES = %w[database.dump settings.env.enc files.txt].freeze

      def initialize(root:, snapshot_id:, keep:, store: Offsite.store, log: nil)
        @catalog = Catalog.new(root)
        @snapshot_id = snapshot_id
        @keep = keep
        @store = store
        @log = log || ->(_message) { }
      end

      def call
        Lock.hold(@catalog.root) do
          snapshot = @catalog.find(@snapshot_id)
          remote_files = @store.list("files/")
          copied, bytes = copy_files(snapshot, remote_files)
          copy_snapshot(snapshot)
          pruned = prune(remote_files)
          Result.new(copied: copied, bytes_copied: bytes, pruned: pruned)
        end
      rescue Catalog::Error => e
        raise Error, e.message
      end

      private

      def copy_files(snapshot, remote_files)
        @log.call("Copying backup #{snapshot.id} off-site (#{Offsite.location})…")
        copied = 0
        bytes = 0
        File.foreach(snapshot.path("files.txt")) do |line|
          key = line.chomp
          local = @catalog.file_path(key)
          remote = remote_key(key)
          # A file missing from the folder is missing from the backup too (see its manifest).
          next unless File.file?(local)
          next if remote_files[remote] == File.size(local)

          @store.upload(remote, local)
          remote_files[remote] = File.size(local)
          copied += 1
          bytes += File.size(local)
          @log.call("  #{copied} files copied off-site…") if (copied % 500).zero?
        end
        [ copied, bytes ]
      end

      def copy_snapshot(snapshot)
        SNAPSHOT_FILES.each do |name|
          path = snapshot.path(name)
          @store.upload("snapshots/#{snapshot.id}/#{name}", path) if File.file?(path)
        end
        @store.upload("snapshots/#{snapshot.id}/manifest.json", snapshot.path("manifest.json"))
      end

      # Returns the ids of the backups removed from the bucket.
      def prune(remote_files)
        listing = @store.list("snapshots/")
        ids = Offsite.snapshot_keys(listing)
        finished = ids.select { |_id, names| names.include?("manifest.json") }.keys.sort.reverse
        kept = finished.first(@keep)
        # Unfinished copies are left from a copy that stopped (this one holds the lock).
        removed = ids.keys - kept
        doomed = listing.keys.select { |key| removed.include?(key.delete_prefix("snapshots/").split("/", 2).first) }
        @store.delete(doomed) if doomed.any?
        old = removed & finished
        @log.call("Removed #{old.size} old backup(s) off-site, keeping the newest #{@keep}") if old.any?
        remove_unneeded_files(kept, ids, remote_files)
        old
      end

      def remove_unneeded_files(kept, ids, remote_files)
        # Without every list, a needed file could look unneeded: leave them all.
        return if kept.empty? || kept.any? { |id| !ids[id].include?("files.txt") }

        needed = Set.new
        kept.each do |id|
          list = @store.read("snapshots/#{id}/files.txt") or return
          list.each_line { |line| needed << remote_key(line.chomp) }
        end
        unneeded = remote_files.keys.reject { |key| needed.include?(key) }
        return if unneeded.empty?

        @store.delete(unneeded)
        @log.call("Removed #{unneeded.size} stored file(s) off-site that no backup needs any more")
      end

      def remote_key(key) = "files/#{key[0, 2]}/#{key[2, 2]}/#{key}"
    end
  end
end
