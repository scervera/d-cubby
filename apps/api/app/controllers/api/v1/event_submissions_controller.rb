module Api
  module V1
    # Reviewing what guests sent, for owners, admins and editors.
    class EventSubmissionsController < BaseController
      PER_PAGE = 50

      before_action :require_writer!, except: :submitter
      before_action :load_submission, only: %i[show approve reject restore]

      # GET /api/v1/events/:event_id/submissions?status=pending&page=1&guest_id=
      # guest_id is for owners and admins.
      def index
        status = params.fetch(:status, "pending").to_s
        return render_error("Unknown status", :bad_request) unless status.in?(EventSubmission::REVIEWABLE)

        submissions = Current.tenant.events.find(params[:event_id]).submissions.where(status: status)
        if params[:guest_id].present?
          return render_error("Forbidden", :forbidden) unless current_user.admin?

          submissions = submissions.where(guest_id: params[:guest_id])
        end
        page = [ params[:page].to_i, 1 ].max
        rows = submissions.includes(:guest, :reviewed_by, :asset).with_attached_file.with_attached_preview
                          .order(:created_at, :id).offset((page - 1) * PER_PAGE).limit(PER_PAGE)
        render_success(submissions: rows.map { |row| EventPresenter.submission(row, current_user) },
                       page: page, per_page: PER_PAGE, total: submissions.count)
      end

      def show = render_submission

      def approve = review(@submission.approve!(current_user))
      def reject = review(@submission.reject!(current_user))
      def restore = review(@submission.restore!)

      # GET /api/v1/assets/:asset_id/submitter — who sent an asset that came from an event.
      # Others than owners and admins learn only that a guest did.
      def submitter
        asset = Dam::Asset.where(tenant: Current.tenant).find(params[:asset_id])
        authorize asset, :show?
        # An edited version came from the same guest as its original.
        submission = EventSubmission.includes(:guest, :event).find_by(asset_id: [ asset.id, asset.root_asset.id ], duplicate: false)
        return render_success(submitted_by_guest: false) unless submission

        json = { submitted_by_guest: true }
        if current_user.admin?
          json.merge!(submitter: EventPresenter.guest(submission.guest), event: submission.event.slice(:id, :name))
        end
        render_success(json)
      end

      private

      def load_submission
        @submission = EventSubmission.joins(:event).where(events: { organization_id: Current.tenant.id }, status: EventSubmission::REVIEWABLE)
                                     .find(params[:id])
      end

      def review(done)
        return render_submission if done

        render_error("Someone has already reviewed this", :conflict)
      rescue ActiveRecord::RecordInvalid => e
        render_validation_errors(e.record)
      end

      def render_submission = render_success(submission: EventPresenter.submission(@submission, current_user))
    end
  end
end
