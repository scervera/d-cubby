# Whether Cloudflare keeps copies of D-cubby's API answers, which it must never do: a copy
# cached from one person's request goes to anyone who asks for the same address, and an
# upload's status never changes. It happens when the zone has caching rules made for another
# site on the same domain (APO, or "Cache Everything" for a WordPress site's uploads) that
# ignore D-cubby's no-store headers (see ApiCacheMiddleware).
#
# Asks for GET /api/v1/cache_probe twice under addresses shaped like D-cubby's own, each with
# a new random segment so no older copy can answer: the probe answers a new value every time,
# so the same value twice, or Cloudflare saying HIT, means it kept a copy.
module CloudflareCache
  # A plain API address, and ones a rule for uploads or downloads would match.
  SHAPES = [ "", "/uploads/1", "/assets/1/download" ].freeze
  KEPT = %w[HIT STALE UPDATING REVALIDATED EXPIRED].freeze

  module_function

  # [ok, line] for the site at domain, or nil when it doesn't go through Cloudflare.
  def part(domain)
    SHAPES.each do |shape|
      path = "/api/v1/cache_probe/#{SecureRandom.hex(8)}#{shape}"
      first = CloudflareOrigin.fetch("https://#{domain}#{path}")
      return nil unless CloudflareOrigin.through_cloudflare?(first)

      second = CloudflareOrigin.fetch("https://#{domain}#{path}")
      status = second["cf-cache-status"].to_s.upcase
      return [ false, kept_line(domain, path.sub(%r{cache_probe/\h+}, "cache_probe/…"), status) ] if
        KEPT.include?(status) || (second.body.present? && second.body == first.body)
    end
    [ true, "Cloudflare doesn't keep copies of D-cubby's API answers." ]
  rescue StandardError => e
    [ false, "Couldn't check whether Cloudflare keeps copies of API answers: #{e.message}" ]
  end

  def kept_line(domain, path, status)
    "Cloudflare keeps copies of D-cubby's API answers (#{path}#{": #{status}" if status.present?}), so it can " \
      "show people answers meant for someone else, and uploads look stuck. A caching rule in the zone, made " \
      "for another site on the same domain, ignores D-cubby's no-store headers. In Cloudflare: under " \
      "Caching > Cache Rules, add a rule for the hostname #{domain} that bypasses the cache, last in the " \
      "list; limit APO and any Page Rule that caches everything to your other hostnames; then purge the " \
      "cache for #{domain}."
  end
end
