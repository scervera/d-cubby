module Api
  module V1
    module Guest
      # A confirmed device sending files. A file is announced first, then sent in pieces:
      #   POST submissions { client_id, filename, byte_size }  -> { id, received_bytes }
      #   PUT  submissions/:id/chunk?offset=N                  with up to 8 MB as the body
      # After an interruption, received_bytes says where to go on.
      class SubmissionsController < BaseController
        before_action :authenticate_device!

        def index
          render json: { event: EventPresenter.public(@signup.event), name: @guest.name,
                         submissions: @guest.submissions.order(:id).map { |s| EventPresenter.own_submission(s) } }
        end

        def show = render_submission(@guest.submissions.find(params[:id]))

        def create
          # One at a time per guest, so files announced together can't pass the limit.
          @guest.with_lock do
            existing = @guest.submissions.find_by(client_id: params.require(:client_id).to_s)
            # Sending a file again after it failed starts over.
            existing = existing.destroy! && nil if existing&.failed?
            next render_submission(existing) if existing

            if @guest.submissions.where.not(status: "failed").count >= @signup.event.max_files_per_guest
              next render_error(:too_many_files, "You've sent as many files as this event allows.", max_files: @signup.event.max_files_per_guest)
            end

            submission = @guest.submissions.new(params.permit(:client_id, :filename, :byte_size).merge(event: @signup.event))
            next render_error(:invalid, submission.errors.full_messages.to_sentence, details: submission.errors.to_hash) unless submission.valid?
            next render_server_full unless Events::DiskSpace.room_for?(submission.byte_size)

            submission.save!

            render_submission(submission, :created)
          end
        end

        def chunk
          submission = @guest.submissions.find(params[:id])
          return render_submission(submission) unless submission.uploading?

          case submission.upload.append(request.body, offset: Integer(params.require(:offset), 10, exception: false))
          when :conflict
            return render_error(:wrong_offset, "Send the next piece from received_bytes.", :conflict, received_bytes: submission.upload.received_bytes)
          when :too_large
            return render_error(:too_large, "That piece is too large.", :content_too_large)
          end

          finish(submission) if submission.upload.complete?
          render_submission(submission.reload)
        rescue Errno::ENOSPC
          # What arrived stays; the device goes on from received_bytes when there's room.
          Rails.logger.error "Events: the disk is full, a guest's upload stopped"
          render_server_full
        end

        private

        def authenticate_device!
          @signup = EventSignup.authenticate(request.authorization.to_s[/\ABearer (.+)\z/, 1])
          return render_error(:signed_out, "This event is closed, or this device isn't signed up for it.", :unauthorized) unless @signup

          @guest = @signup.guest
        end

        # Only the request that changes the status starts the job.
        def finish(submission)
          changed = EventSubmission.where(id: submission.id, status: "uploading").update_all(status: "processing", updated_at: Time.current)
          EventSubmissionJob.perform_later(submission.id) if changed == 1
        end

        def render_server_full = render_error(:server_full, "The server is out of space. Try again later.", :insufficient_storage)

        def render_submission(submission, status = :ok)
          render json: { submission: EventPresenter.own_submission(submission) }, status: status
        end
      end
    end
  end
end
