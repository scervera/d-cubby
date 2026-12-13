module Backups
  # The backup folder's lock (<folder>/.lock): one backup or prune at a time.
  module Lock
    module_function

    def hold(root)
      File.open(File.join(root, ".lock"), File::RDWR | File::CREAT, 0o644) do |lock|
        raise AlreadyRunning, "Another backup is running in #{root}." unless lock.flock(File::LOCK_EX | File::LOCK_NB)

        yield
      end
    end
  end
end
