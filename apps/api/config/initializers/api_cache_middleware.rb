# API answers are for the person who asked: no shared cache may keep them. A Cloudflare zone
# in front of D-cubby (behind the proxy or through a tunnel) can have caching rules made for
# another site on the same domain, such as APO or "Cache Everything" for a WordPress site's
# /wp-content/uploads/. A copy cached from one person's request would then be handed to
# anyone who asks for the same address, and an upload's status would never change.
#
# So every /api/ answer that isn't deliberately public (guest signup pages are) says
# "private, no-store", and CDN-Cache-Control and Cloudflare-CDN-Cache-Control tell caches in
# between not to keep it. A private answer a browser may keep for a while (max-age above 0)
# keeps its own Cache-Control. A zone rule that ignores the origin's headers still wins:
# CloudflareCache checks for that.
#
# GET /api/v1/cache_probe[/anything] is CloudflareCache's test: a new random value each time,
# sent with the same headers, so a repeated value means something in between kept a copy.
class ApiCacheMiddleware
  PREFIX = "/api/".freeze
  PROBE = %r{\A/api/v1/cache_probe(?:/|\z)}
  NO_STORE = "private, no-store".freeze
  CDN_HEADERS = { "cdn-cache-control" => "no-store", "cloudflare-cdn-cache-control" => "no-store" }.freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    path = env["PATH_INFO"].to_s
    return @app.call(env) unless path.start_with?(PREFIX)
    return probe if path.match?(PROBE)

    status, headers, body = @app.call(env)
    [ status, guard(headers), body ]
  end

  private

  def probe
    headers = { "content-type" => "application/json", "cache-control" => NO_STORE }.merge(CDN_HEADERS)
    [ 200, headers, [ %({"probe":"#{SecureRandom.hex(16)}"}) ] ]
  end

  def guard(headers)
    key = headers.keys.find { |k| k.to_s.casecmp?("cache-control") }
    value = key ? headers[key].to_s : ""
    return headers if value.match?(/\bpublic\b/i)

    unless browser_may_keep?(value)
      headers.delete(key) if key
      headers["cache-control"] = NO_STORE
    end
    CDN_HEADERS.each { |name, v| headers[name] = v }
    headers
  end

  # Private, and either no-store already or a browser-only lifetime above 0.
  def browser_may_keep?(value)
    return false unless value.match?(/\bprivate\b/i)

    value.match?(/\bno-store\b/i) || value[/\bmax-age=(\d+)/i, 1].to_i.positive?
  end
end

Rails.application.config.middleware.insert_before 0, ApiCacheMiddleware
