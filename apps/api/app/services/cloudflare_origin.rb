require "net/http"

# A server behind Cloudflare's proxy (CADDY_TLS=cloudflare, chosen in install.sh). Caddy serves
# a Cloudflare Origin Certificate, kept in .env as CLOUDFLARE_ORIGIN_CERT (base64 PEM; the key
# never reaches Rails' code here). DROP_ADDRESS is the optional DNS-only name for network drop
# folders, which Finder and Windows Explorer need for files over Cloudflare's 100 MB limit.
module CloudflareOrigin
  # Warn this many days before the certificate ends.
  WARN_DAYS = 30
  # The daily job emails the admins on these days left (and every day once it has ended).
  REMINDER_DAYS = [ 30, 14, 7, 3, 1 ].freeze

  Result = Struct.new(:ok, :lines)

  module_function

  def enabled? = ENV["CADDY_TLS"] == "cloudflare"

  def domain = ENV["CADDY_SITE_ADDRESS"].to_s.downcase

  def drop_address = (ENV["DROP_ADDRESS"].to_s.downcase.presence if enabled?)

  def certificate
    pem = Base64.decode64(ENV["CLOUDFLARE_ORIGIN_CERT"].to_s)
    OpenSSL::X509::Certificate.new(pem) if pem.present?
  rescue OpenSSL::X509::CertificateError
    nil
  end

  def ends_at = certificate&.not_after

  # Whole days until the certificate ends (negative once it has).
  def days_left(now: Time.current)
    ends = ends_at
    ((ends - now) / 1.day).floor if ends
  end

  # Why the certificate can't serve the site, or nil.
  def certificate_problem
    cert = certificate
    return "There's no readable Origin Certificate in .env (CLOUDFLARE_ORIGIN_CERT)." unless cert
    return "The certificate isn't a Cloudflare Origin Certificate." unless cert.issuer.to_s.match?(/CloudFlare Origin/i)
    unless OpenSSL::SSL.verify_certificate_identity(cert, domain)
      return "The certificate is for #{names(cert).join(', ')}, not #{domain}."
    end

    "The certificate ended on #{cert.not_after.to_date}." if cert.not_after <= Time.current
  end

  def names(cert = certificate)
    ext = cert&.extensions&.find { |e| e.oid == "subjectAltName" }
    ext ? ext.value.split(",").map { |n| n.strip.delete_prefix("DNS:") } : []
  end

  # A HEAD-like GET of url, without following redirects. Returns the response, or raises.
  def fetch(url, timeout: 10)
    uri = URI(url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: timeout, read_timeout: timeout) do |http|
      http.request(Net::HTTP::Get.new(uri, "User-Agent" => "D-cubby check"))
    end
  end

  def through_cloudflare?(response) = response["cf-ray"].present?

  # The live check: the certificate, the site through Cloudflare, and the drop address.
  def check
    parts = [ certificate_part, site_part ]
    parts << CloudflareCache.part(domain) if parts.last.first
    parts.compact!
    parts << drop_part if drop_address
    Result.new(parts.all?(&:first), parts.map(&:last))
  end

  # Each part is [ok, line].
  def certificate_part
    problem = certificate_problem
    return [ false, problem ] if problem

    days = days_left
    line = "Origin Certificate for #{names.join(', ')}, valid until #{ends_at.to_date} (#{days} days)."
    line += " Make a new one soon (SSL/TLS > Origin Server in Cloudflare), then run dcubby reconfigure." if days <= WARN_DAYS
    [ true, line ]
  end

  def site_part
    url = "https://#{domain}/health"
    response = fetch(url)
    code = response.code.to_i
    if !through_cloudflare?(response)
      [ false, "#{domain} doesn't go through Cloudflare's proxy: in Cloudflare's DNS settings, set its record to Proxied (orange cloud)." ]
    elsif code.between?(300, 399) && response["location"].to_s.start_with?("https://#{domain}")
      [ false, "Cloudflare's SSL/TLS mode is Flexible, so pages redirect in a loop. Set it to Full (strict)." ]
    elsif code == 526
      [ false, "Cloudflare doesn't accept this server's certificate (error 526). Check that the Origin Certificate is for #{domain}." ]
    elsif code == 525
      [ false, "Cloudflare couldn't start HTTPS with this server (error 525). Check that D-cubby is running and port 443 is open to Cloudflare." ]
    elsif [ 521, 522, 523 ].include?(code)
      [ false, "Cloudflare can't reach this server (error #{code}). Check that port 443 is open to Cloudflare's addresses." ]
    elsif code == 200
      [ true, "#{domain} answers through Cloudflare." ]
    elsif !from_d_cubby?(response)
      [ false, blocked_line(response) ]
    else
      [ false, "#{url} answered #{code} through Cloudflare." ]
    end
  rescue StandardError => e
    [ false, "Couldn't open #{url} from this server: #{e.message}" ]
  end

  # D-cubby answers /health with its own JSON; anything else came from Cloudflare.
  def from_d_cubby?(response) = response.body.to_s.include?('"status":"ok"')

  # Cloudflare answered the check itself (403, 429…): a security setting stopped this
  # server's own request, as it often does for datacenter addresses. Says which, and how to
  # let it through.
  def blocked_line(response, site = domain)
    error = response.body.to_s[/(?:error code:?|cf-error-code">)\s*(\d{4})/i, 1]
    details = [ "HTTP #{response.code}", ("Cloudflare error #{error}" if error), ("Ray ID #{response['cf-ray']}" if response["cf-ray"]) ].compact
    address = server_address(site)
    "Cloudflare's security settings refused this server's own test (#{details.join(', ')}), so it can't " \
      "confirm the site from here. Browsers may still get through. In Cloudflare, Security > Events " \
      "shows which rule it was. To let the test through, add a WAF custom rule that skips " \
      "security for #{address ? "this server's address, #{address}" : "this server's address"}, or turn off " \
      "Bot Fight Mode (Security > Bots)."
  end

  # This server's public address, as Cloudflare sees it (from its trace page), or nil.
  def server_address(site = domain)
    response = fetch("https://#{site}/cdn-cgi/trace", timeout: 5)
    response.body.to_s[/^ip=(\S+)$/, 1] if response.code == "200"
  rescue StandardError
    nil
  end

  # The drop address must reach this server directly: no Cloudflare, and the redirect that
  # D-cubby's Caddy sends for every path but /dav.
  def drop_part
    drop = drop_address
    response = fetch("https://#{drop}/")
    if through_cloudflare?(response)
      [ false, "#{drop} goes through Cloudflare's proxy: set its DNS record to DNS only (grey cloud), or drop folders stay limited to 100 MB a file." ]
    elsif response.code.to_i == 308 && response["location"].to_s.start_with?("https://#{domain}")
      [ true, "Drop folders use #{drop}, which reaches this server directly (DNS only)." ]
    else
      [ false, "#{drop} answered #{response.code}, not as this D-cubby server. Check that its DNS record points at this server." ]
    end
  rescue OpenSSL::SSL::SSLError => e
    [ false, "#{drop} has no valid certificate yet (#{e.message}). Its record must be DNS only, and ports 80 and 443 open to everyone, for Let's Encrypt." ]
  rescue StandardError => e
    [ false, "Couldn't open https://#{drop}/ from this server: #{e.message}. (Some routers can't reach their own public address: then try it from another network.)" ]
  end
end
