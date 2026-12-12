module Api
  module V1
    # The folders a watched folder can point at, for the picker in the watched-folder form.
    # In Docker the only root is /watched, and its folders are the ones attached on the server
    # with `dcubby watchers`; their subfolders are listed too. Attaching a folder changes the
    # containers' mounts, so it is never done from here.
    class WatchedFolderChoicesController < BaseController
      # Attached folders, and two levels of subfolders below them.
      MAX_DEPTH = 3
      MAX_FOLDERS = 500

      before_action :require_watched_folder_manager!

      # GET /api/v1/watched_folder_choices
      # { roots: ["/watched"], folders: [{ path:, depth:, in_use: }], truncated: }
      def index
        in_use = tenant_scope(Dam::WatchedFolder).pluck(:path).map { |path| path.chomp("/") }.to_set
        folders = []
        truncated = false
        roots.each do |root|
          truncated ||= collect(root, 1, folders)
        end
        render_success(
          roots: roots,
          folders: folders.map { |f| f.merge(in_use: in_use.include?(f[:path])) },
          truncated: truncated
        )
      end

      private

      # Same rule as the dam gem's watched-folder controller.
      def require_watched_folder_manager!
        render_error("Forbidden", :forbidden) unless current_user.admin? || current_user.tenant_owner?
      end

      def roots
        @roots ||= Array(Dam.config.watched_folder_roots).map { |root| root.to_s.chomp("/") }.reject(&:empty?)
      end

      # Adds the visible subfolders of dir, depth first, in name order. Symlinks are skipped,
      # so the list never leaves the roots. Returns true if the list was cut short.
      def collect(dir, depth, folders)
        return false if depth > MAX_DEPTH

        subfolders(dir).each do |path|
          return true if folders.size >= MAX_FOLDERS

          folders << { path: path, depth: depth }
          return true if collect(path, depth + 1, folders)
        end
        false
      end

      def subfolders(dir)
        Dir.children(dir).sort.filter_map do |name|
          next if name.start_with?(".")

          path = File.join(dir, name)
          path if File.lstat(path).directory?
        rescue SystemCallError
          nil
        end
      rescue SystemCallError
        []
      end
    end
  end
end
