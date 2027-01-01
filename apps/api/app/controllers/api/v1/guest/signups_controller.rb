module Api
  module V1
    module Guest
      # Accepting an invitation: the event, the form, and confirming with a code.
      class SignupsController < BaseController
        # Generous: everyone at a venue may share one address. Codes have their own limits.
        rate_limit to: 300, within: 1.minute, with: -> { too_many_requests }

        # GET /api/v1/guest/events/:token
        def event = render(json: { event: EventPresenter.public(find_event) })

        # GET /api/v1/guest/events/:token/qr — the invitation link as a QR code (PNG). Public,
        # like the link, so it can be put on a website.
        def qr
          png = Events::QrCode.png(find_event.url)
          expires_in 1.hour, public: true
          send_data png, type: "image/png", disposition: "inline", filename: "invitation-qr.png"
        end

        # POST /api/v1/guest/events/:token/signups
        #   { name, email, mobile, terms_version, accept_terms, accept_texts, locale }
        def create
          event = find_event
          return render_closed unless event.open?

          terms = event.current_terms
          if params[:terms_version].to_i != terms.version
            return render_error(:terms_changed, "The terms have changed. Read them again.", :conflict)
          end

          signup = event.signups.new(params.permit(:name, :email, :mobile).merge(terms: terms))
          signup.terms_accepted_at = Time.current if accepted?(:accept_terms)
          signup.texts_accepted_at = Time.current if accepted?(:accept_texts)
          return render_error(:contact_needed, "Enter an email address or mobile number we can send a code to.") unless signup.choose_channel
          return render_error(:invalid, signup.errors.full_messages.to_sentence, details: signup.errors.to_hash) unless signup.save

          send_code(signup, :created)
        end

        # POST /api/v1/guest/signups/:uid/code { locale } — another code; the earlier one stops working.
        def resend
          signup = EventSignup.find_by!(uid: params[:uid])
          return render_closed unless signup.event.open?
          return render_error(:already_confirmed, "This sign-up is already confirmed.", :conflict) if signup.confirmed?

          send_code(signup, :ok)
        end

        # POST /api/v1/guest/signups/:uid/confirm { code }
        def confirm
          signup = EventSignup.find_by!(uid: params[:uid])
          return render_closed unless signup.event.open?

          token = signup.confirm!(params.require(:code))
          return render_error(:wrong_code, "That code is wrong or has expired.") unless token
          return render_error(:removed, "You can't send files to this event.", :forbidden) if signup.guest.removed?

          render json: { token: token, name: signup.guest.name }
        end

        private

        def find_event = Event.where.not(published_at: nil).find_by!(token: params[:token])

        def accepted?(name) = ActiveModel::Type::Boolean.new.cast(params[name]) == true

        def send_code(signup, status)
          result = Events::SendCode.call(signup, ip: request.remote_ip, locale: params[:locale].to_s)
          return render(json: { signup: signup.uid, channel: signup.channel, sent_to: signup.contact }, status: status) if result.ok
          return too_many_requests if result.reason == :limited

          render_error(:not_sent, "The code couldn't be sent. Check what you entered, or try again later.", :bad_gateway, signup: signup.uid)
        end

        def render_closed = render_error(:closed, "This event is closed.", :gone)

        def too_many_requests = render_error(:too_many, "Too many codes were requested. Try again later.", :too_many_requests)
      end
    end
  end
end
