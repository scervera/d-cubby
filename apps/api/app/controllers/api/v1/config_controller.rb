module Api
  module V1
    # Settings the web app needs to render. Public parts are what the sign-in and setup
    # pages need; feature flags are added for signed-in users. Never includes secrets.
    class ConfigController < BaseController
      skip_before_action :authenticate_user!
      before_action :authenticate_user_if_present

      def show
        org = Organization.current
        config = {
          app_version: DCubby::VERSION,
          # Identifies this library whatever address reaches it (a new name, a moved
          # server, a restore from backup). Nil until setup creates the organization.
          server_id: org&.server_id,
          setup_needed: !User.exists?,
          organization: org && OrganizationPresenter.public(org),
          password_reset_by_email: Integrations.smtp_enabled?,
          # Read by the Mac app before it signs in.
          # events: whether Events are turned on (EVENTS_ENABLED), so the web app shows them.
          features: { desktop_sync: Dam.feature_flags[:desktop_sync] == true, events: DCubby.events_enabled?,
                      server_helper: ServerHelper.enabled? },
          # LAN HTTPS: the public page that hands out the root certificate to trust.
          ca_trust_url: ca_trust_url
        }
        if current_user
          ai = Integrations.ai_status
          config.merge!(
            max_file_size_gb: ENV["DAM_MAX_FILE_SIZE_GB"].presence&.to_f,
            # What the library takes, by extension, so the Mac app can skip other files
            # before sending them.
            accepted_types: Dam::Asset.accepted_file_types,
            ai_tagging_enabled: ai[:configured],
            ai_provider: ai[:provider],
            face_detection_enabled: Dam.face_detection_enabled?,
            smtp_enabled: Integrations.smtp_enabled?,
            watermark_enabled: org&.watermark_available? == true,
            # Public beta: false until the organization acknowledged the beta notice (setup
            # asks for it; older workspaces see a notice until an admin acknowledges it).
            beta_acknowledged: org&.beta_acknowledged? == true,
            # Whether watched folders can take drops over WebDAV, and if not, why. `url` lists
            # every folder the user may drop into; behind Cloudflare it's on the drop folder
            # address, so clients take it from here rather than from the server's address.
            network_drops: network_drops_config
          )
        end
        render_success(config)
      end

      private

      def ca_trust_url
        return unless ENV["CADDY_TLS"] == "internal"

        host = URI.parse(ENV.fetch("APP_URL", "")).host
        "http://#{host}/trust" if host.present?
      rescue URI::InvalidURIError
        nil
      end

      def network_drops_config
        available = NetworkDrops.root.present? && NetworkDrops.unavailable_reason.nil?
        { available: available,
          reason: NetworkDrops.root.present? ? NetworkDrops.unavailable_reason : "Network drops aren't set up on this server.",
          url: (NetworkDrops.dav_root_url if available),
          max_file_mb: NetworkDrops.max_file_mb }
      end
    end
  end
end
