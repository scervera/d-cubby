module Api
  module V1
    # Submitter records, for owners and admins only.
    class EventGuestsController < BaseController
      before_action :require_admin!
      before_action { @event = Current.tenant.events.find(params[:event_id]) }

      def index
        # { guest id => { status => count } }
        counts = @event.submissions.group(:guest_id, :status).count.each_with_object(Hash.new { |h, id| h[id] = {} }) do |((id, status), count), all|
          all[id][status] = count
        end
        guests = @event.guests.order(:name, :id).map { |guest| EventPresenter.guest(guest).merge(counts: counts[guest.id]) }
        render_success(guests: guests)
      end

      # PATCH /api/v1/events/:event_id/guests/:id { removed: true | false }
      def update
        guest = @event.guests.find(params[:id])
        ActiveModel::Type::Boolean.new.cast(params.require(:removed).to_s) ? guest.remove! : guest.allow!
        render_success(guest: EventPresenter.guest(guest))
      end
    end
  end
end
