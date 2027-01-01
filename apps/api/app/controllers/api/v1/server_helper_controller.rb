module Api
  module V1
    # The server helper (ServerHelper): the server's owner runs dcubby commands on the
    # server from the Mac app (Licensed Edition). Anything that changes the server needs
    # the owner's password again (422 with details.password when it's missing or wrong).
    #
    #   GET  /api/v1/server_helper                    is it running; the latest jobs
    #   POST /api/v1/server_helper/jobs               { command:, params: {}, secrets: {}, password: }
    #   GET  /api/v1/server_helper/jobs/:id?offset=N  a job's state and its log from byte N
    class ServerHelperController < BaseController
      before_action :require_owner!
      before_action :require_helper!

      rate_limit to: 30, within: 1.minute, only: :create,
                 with: -> { render_error("Too many server commands. Wait a minute.", :too_many_requests) }

      def show = render_success(ServerHelper.overview)

      def create
        command = params.require(:command).to_s
        if ServerHelper.confirm?(command) && !current_user.authenticate(params[:password].to_s)
          # 422 on the password field, not 401 (which tells the Mac app to sign in again) or
          # 403 (which says the account isn't the owner).
          return render_error("Enter your password to confirm.", :unprocessable_content,
                              details: { password: [ "is missing or wrong" ] })
        end
        unless ServerHelper.online?
          return render_error("The server helper isn't running on the server. Start it there with: dcubby helper on",
                              :service_unavailable)
        end

        id = ServerHelper.request(command, params: permitted(:params), secrets: permitted(:secrets), user: current_user)
        Rails.logger.info("[server_helper] #{current_user.email} asked for #{command} (job #{id})")
        render_success(ServerHelper.job(id), :accepted)
      rescue ServerHelper::Error => e
        render_error(e.message, :unprocessable_content)
      end

      def job
        found = ServerHelper.job(params[:id].to_s, offset: params[:offset].to_i)
        found ? render_success(found) : render_error("Not found", :not_found)
      end

      private

      def require_owner!
        render_error("Forbidden", :forbidden) unless current_user&.owner?
      end

      def require_helper!
        return if ServerHelper.enabled?

        render_error("The server helper isn't set up on this server (Licensed Edition: dcubby helper on).", :not_found)
      end

      # Flat string values only.
      def permitted(key)
        value = params[key]
        return {} if value.blank?
        raise ServerHelper::Error, "#{key} must be an object" unless value.respond_to?(:to_unsafe_h)

        value.to_unsafe_h.transform_values { |v| v.is_a?(Hash) || v.is_a?(Array) ? raise(ServerHelper::Error, "#{key}: flat values only") : v }
      end
    end
  end
end
