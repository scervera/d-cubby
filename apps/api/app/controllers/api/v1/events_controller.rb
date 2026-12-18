module Api
  module V1
    # Events that guests send photos and videos to. Owners and admins manage them; editors
    # can see them, to review.
    class EventsController < BaseController
      MAX_INVITATIONS = 100

      before_action :require_writer!, only: %i[index show]
      before_action :require_admin!, except: %i[index show]
      before_action :load_event, except: %i[index create]
      rate_limit to: 20, within: 1.hour, only: :invitations, by: -> { current_user.id },
                 with: -> { render_error("Too many invitations at once. Try again in an hour.", :too_many_requests) }

      def index
        events = Current.tenant.events.order(created_at: :desc)
        pending = EventSubmission.pending.where(event: events).group(:event_id).count
        render_success(events: events.map { |event| EventPresenter.summary(event, pending_count: pending.fetch(event.id, 0)) })
      end

      def show = render_event

      def create
        @event = Current.tenant.events.new(event_params.merge(created_by: current_user))
        @event.save ? render_event(:created) : render_validation_errors(@event)
      end

      def update
        @event.update(event_params) ? render_event : render_validation_errors(@event)
      end

      def destroy
        @event.destroy ? head(:no_content) : render_validation_errors(@event)
      end

      # POST /api/v1/events/:id/publish — also reopens a closed event.
      def publish
        @event.publish! ? render_event : render_validation_errors(@event)
      end

      def close
        @event.close!
        render_event
      end

      # POST /api/v1/events/:id/invitations { emails: [] } — each person gets their own email.
      # The addresses aren't saved with the event.
      def invitations
        return render_error("Publish the event first") unless @event.open?
        return render_error("Email isn't set up on this server") unless Integrations.smtp_enabled?

        emails = Array(params.require(:emails)).map { |email| email.to_s.strip.downcase }.reject(&:empty?).uniq
        return render_error("Enter at least one email address") if emails.empty?
        return render_error("Send to #{MAX_INVITATIONS} addresses at a time, at most") if emails.size > MAX_INVITATIONS

        invalid = emails.grep_v(URI::MailTo::EMAIL_REGEXP)
        return render_error("Check these addresses: #{invalid.first(5).join(', ')}") if invalid.any?

        emails.each { |email| EventMailer.invitation(@event, email).deliver_later }
        render_success({ sent: emails.size }, :accepted)
      end

      private

      def load_event = @event = Current.tenant.events.find(params[:id])

      def event_params
        params.require(:event).permit(:name, :description, :terms, :closes_at, :max_file_size_mb, :max_files_per_guest)
      end

      def render_event(status = :ok) = render_success({ event: EventPresenter.detail(@event, current_user) }, status)
    end
  end
end
