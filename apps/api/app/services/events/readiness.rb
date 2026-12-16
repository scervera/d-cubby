require "ipaddr"

module Events
  # What still keeps an event from being published.
  module Readiness
    LOCAL_SUFFIXES = %w[.local .localhost .lan .home .internal .home.arpa].freeze

    module_function

    # [{ code:, message: }], empty when the event can be published.
    def problems(event)
      problems = []
      problems << problem(:terms, "Add the terms guests must agree to.") if event.terms.blank?
      problems << problem(:closing_date, "Choose a closing date in the future.") unless event.closes_at&.future?
      unless Sms.enabled? || Integrations.smtp_enabled?
        problems << problem(:no_codes, "Set up email (SMTP) or text messages on the server first, so guests can be sent a confirmation code.")
      end
      unless public_address?
        problems << problem(:not_public, "Guests can't reach this server from the internet. Events need a public address with HTTPS.")
      end
      problems
    end

    # Whether APP_URL looks reachable from a phone on cell data. A public name can still
    # point at a private address; that can't be told from here.
    def public_address?(url = ENV["APP_URL"])
      uri = URI.parse(url.to_s)
      host = uri.hostname.to_s.downcase
      return false unless uri.is_a?(URI::HTTPS) && host.present?
      # LAN HTTPS: phones don't trust the server's own certificate authority.
      return false if ENV["CADDY_TLS"] == "internal"

      ip = ip_address(host)
      return !(ip.private? || ip.loopback? || ip.link_local?) if ip

      host.include?(".") && !host.end_with?(*LOCAL_SUFFIXES)
    rescue URI::InvalidURIError
      false
    end

    def ip_address(host)
      IPAddr.new(host)
    rescue IPAddr::Error
      nil
    end

    def problem(code, message) = { code: code, message: message }
  end
end
