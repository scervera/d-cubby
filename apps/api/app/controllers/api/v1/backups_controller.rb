module Api
  module V1
    # Settings → Backups: status and history, "Back up now", and the schedule. Where backups
    # go (the folder and the passphrase) is set on the server with `dcubby backup setup`,
    # never here. Restoring is done on the server too (`dcubby restore`).
    class BackupsController < BaseController
      before_action :require_admin!

      rate_limit to: 5, within: 1.minute, only: :create,
                 with: -> { render_error("Too many backups started. Wait a minute.", :too_many_requests) }

      # GET /api/v1/backups
      def show = render_success(BackupsPresenter.call(Current.tenant))

      # POST /api/v1/backups — starts a backup now (in the background).
      def create
        return render_error(Backups::NOT_CONFIGURED, :unprocessable_content) unless Backups.configured?
        return render_error("A backup is already running.", :conflict) if BackupRun.running?

        run = BackupRun.create!(trigger: "manual", requested_by: current_user, started_at: Time.current)
        BackupJob.perform_later("manual", current_user.id, run.id)
        render_success(BackupsPresenter.call(Current.tenant), :accepted)
      end

      # PATCH /api/v1/backups/schedule   { schedule: { hour: 0-23 (UTC) | null, keep: 1-365 } }
      def schedule
        attrs = params.require(:schedule).permit(:hour, :keep)
        changes = {}
        changes[:backup_hour] = attrs[:hour].presence if attrs.key?(:hour)
        changes[:backup_keep] = attrs[:keep] if attrs.key?(:keep)
        org = Current.tenant
        return render_validation_errors(org) unless org.update(changes)

        render_success(BackupsPresenter.call(org))
      end
    end
  end
end
