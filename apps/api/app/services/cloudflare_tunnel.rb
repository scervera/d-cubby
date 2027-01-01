# A server reached through a Cloudflare Tunnel (CADDY_TLS=tunnel, chosen in install.sh).
# cloudflared passes requests to Caddy over plain HTTP on 127.0.0.1:HTTP_PORT, or, when it
# runs on another machine such as this VM's host (TUNNEL_CONNECTOR=remote), on this machine's
# network address. The public address is APP_URL (https://). There is no certificate here:
# Cloudflare serves HTTPS.
module CloudflareTunnel
  Result = Struct.new(:ok, :lines)

  module_function

  def enabled? = ENV["CADDY_TLS"] == "tunnel"

  def domain
    URI.parse(ENV["APP_URL"].to_s).host.to_s.downcase
  rescue URI::InvalidURIError
    ""
  end

  # The port on this server that the tunnel sends requests to.
  def port = ENV["HTTP_PORT"].presence || "80"

  # cloudflared runs on another machine, which sends requests to this one's network address.
  def remote? = ENV["TUNNEL_CONNECTOR"] == "remote"

  def connector = remote? ? "remote" : "local"

  # Where the tunnel sends requests. The network address of a remote install isn't known
  # inside the container, so it's described.
  def service = remote? ? "port #{port} on this machine's network address" : "http://localhost:#{port}"

  def check
    parts = [ site_part ]
    parts << CloudflareCache.part(domain) if parts.first.first
    parts.compact!
    Result.new(parts.all?(&:first), parts.map(&:last))
  end

  # [ok, line]: the site through the tunnel, and why not when it fails.
  def site_part
    url = "https://#{domain}/health"
    response = CloudflareOrigin.fetch(url)
    code = response.code.to_i
    body = response.body.to_s
    if !CloudflareOrigin.through_cloudflare?(response)
      [ false, "#{domain} doesn't go through Cloudflare. Add it to your tunnel as a public hostname " \
               "with the service #{service}: Cloudflare then makes its DNS record." ]
    elsif code == 200 && CloudflareOrigin.from_d_cubby?(response)
      [ true, "#{domain} answers through Cloudflare (tunnel to #{service})." ]
    elsif code == 530 || body.match?(/\b1033\b/)
      [ false, "Cloudflare can't reach your tunnel (error #{body[/\b1033\b/] || code}). " \
               "Check that cloudflared is running on #{remote? ? "the tunnel's machine" : "this server"}." ]
    elsif code == 502
      [ false, bad_gateway_line ]
    elsif code == 404 && !CloudflareOrigin.from_d_cubby?(response)
      [ false, "The tunnel doesn't send #{domain} to D-cubby (404). Add a public hostname for #{domain} with the " \
               "service #{service}; in config.yml, above the last rule." ]
    elsif DIRECT_ERRORS.include?(code)
      [ false, direct_line(code) ]
    elsif !CloudflareOrigin.from_d_cubby?(response)
      [ false, CloudflareOrigin.blocked_line(response, domain) ]
    else
      [ false, "#{url} answered #{code} through Cloudflare." ]
    end
  rescue StandardError => e
    # The name doesn't resolve (Socket::ResolutionError, a SocketError naming getaddrinfo).
    return [ false, no_dns_line ] if e.is_a?(SocketError) && e.message.include?("getaddrinfo")
    [ false, "Couldn't open #{url} from this server: #{e.message}" ]
  end

  # Errors Cloudflare gives only when it connects to a server's own address: never through a
  # tunnel, whose errors are 502 and 530 (1033). So the domain's DNS record isn't the tunnel's.
  DIRECT_ERRORS = [ 520, 521, 522, 523, 525, 526 ].freeze

  def direct_line(code)
    "Cloudflare went straight to a server's address for #{domain} (error #{code}), not through the tunnel: " \
      "its DNS record is an A or AAAA record instead of the tunnel's CNAME. In Cloudflare's DNS records, " \
      "delete the A and AAAA records for #{domain}, then add #{domain} to your tunnel as a public hostname " \
      "with the service #{service}. Cloudflare then makes the CNAME."
  end

  def no_dns_line
    "#{domain} has no DNS record. Add it to your tunnel as a public hostname with the service #{service}: " \
      "Cloudflare then makes a CNAME record to <tunnel ID>.cfargotunnel.com. If the hostname is in the " \
      "tunnel already and there's still no record, add that CNAME yourself in Cloudflare's DNS records " \
      "(Proxied). A record added in the last 30 minutes may not be seen here yet: DNS remembers for " \
      "a while that a name had none."
  end

  def bad_gateway_line
    if remote?
      "The tunnel can't reach D-cubby (error 502). Check that the tunnel, or the reverse proxy in front of " \
        "D-cubby, sends #{domain} to #{service} over plain HTTP, that this machine can be reached from the " \
        "tunnel's machine, and that D-cubby is running."
    else
      "The tunnel can't reach D-cubby (error 502). Check that its service for #{domain} is #{service} " \
        "(host.docker.internal instead of localhost if cloudflared runs in Docker), and that D-cubby is running."
    end
  end
end
