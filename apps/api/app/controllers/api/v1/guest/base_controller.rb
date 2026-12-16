module Api
  module V1
    module Guest
      # What guests' devices call. Not a child of Api::V1::BaseController: a guest's token is
      # no user's, and opens nothing but these controllers.
      class BaseController < ActionController::API
        rescue_from(ActiveRecord::RecordNotFound) { render_error(:not_found, "Not found", :not_found) }
        rescue_from(ActionController::ParameterMissing) { |e| render_error(:invalid, e.message, :bad_request) }

        private

        # Each error has a code, which the guest page translates.
        def render_error(code, message, status = :unprocessable_content, **extra)
          render json: { code: code, error: message, **extra }, status: status
        end
      end
    end
  end
end
