module Api
  module V1
    # The signed-in user's own app passwords (for WebDAV drop folders). A new password is
    # returned once, when it is created.
    class AppPasswordsController < BaseController
      rate_limit to: 10, within: 10.minutes, only: :create,
                 with: -> { render_error("Too many new app passwords. Try again in a few minutes.", :too_many_requests) }

      # GET /api/v1/app_passwords
      def index
        render_success(current_user.app_passwords.active.order(created_at: :desc).map { |p| serialize(p) })
      end

      # POST /api/v1/app_passwords { name }
      def create
        app_password = current_user.app_passwords.new(name: params[:name].to_s)
        if app_password.save
          render_success(serialize(app_password).merge(password: app_password.password), :created)
        else
          render_validation_errors(app_password)
        end
      end

      # DELETE /api/v1/app_passwords/:id
      def destroy
        current_user.app_passwords.active.find(params[:id]).revoke!
        head :no_content
      end

      private

      def serialize(app_password)
        app_password.slice(:id, :name, :created_at, :last_used_at)
      end
    end
  end
end
