require "fileutils"

module Backups
  # Keeps the newest `keep` backups in the folder and removes the rest, then removes every
  # stored file that no remaining backup lists in its files.txt. Holds the folder's lock, so
  # it never runs during a backup.
  class Prune
    def initialize(root:, keep:, log: nil)
      @catalog = Catalog.new(root)
      @keep = keep
      @log = log || ->(_message) { }
    end

    # Returns the ids of the backups removed.
    def call
      Lock.hold(@catalog.root) do
        snapshots = @catalog.snapshots
        old = snapshots.drop(@keep)
        old.each { |snapshot| FileUtils.rm_rf(snapshot.dir) }
        @log.call("Removed #{old.size} old backup(s), keeping the newest #{@keep}") if old.any?
        remove_unneeded_files(snapshots.first(@keep))
        old.map(&:id)
      end
    end

    private

    def remove_unneeded_files(kept)
      lists = kept.map { |snapshot| snapshot.path("files.txt") }
      # Without every list, a needed file could look unneeded: leave them all.
      return if kept.empty? || !lists.all? { |list| File.file?(list) }

      needed = Set.new
      lists.each { |list| File.foreach(list) { |line| needed << line.chomp } }
      removed = 0
      Dir.glob(File.join(@catalog.root, "files", "*", "*", "*")).each do |path|
        next if needed.include?(File.basename(path))

        File.delete(path)
        removed += 1
      end
      @log.call("Removed #{removed} stored file(s) no backup needs any more") if removed.positive?
    end
  end
end
