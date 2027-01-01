module Integrations
  # Behind Cloudflare's proxy: the Origin Certificate, the site through the proxy, and the
  # drop folder address (see CloudflareOrigin).
  class CloudflareCheck
    def call
      return Result.new(ok: false, message: "This server isn't set up behind Cloudflare's proxy") unless CloudflareOrigin.enabled?

      result = CloudflareOrigin.check
      Result.new(ok: result.ok, message: result.lines.join("\n"))
    end
  end
end
