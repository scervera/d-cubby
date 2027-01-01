module Integrations
  # Through a Cloudflare Tunnel: the site answers through it (see CloudflareTunnel).
  class TunnelCheck
    def call
      return Result.new(ok: false, message: "This server isn't set up to be reached through a Cloudflare Tunnel") unless CloudflareTunnel.enabled?

      result = CloudflareTunnel.check
      Result.new(ok: result.ok, message: result.lines.join("\n"))
    end
  end
end
