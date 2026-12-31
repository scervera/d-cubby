require "rails_helper"

RSpec.describe CloudflareTunnel do
  def through_tunnel(port: "8080", connector: nil, &)
    with_env("CADDY_TLS" => "tunnel", "CADDY_SITE_ADDRESS" => ":80", "APP_URL" => "https://dam.example.org",
             "HTTP_PORT" => port, "TUNNEL_CONNECTOR" => connector, &)
  end

  def stub_site(status: 200, headers: { "cf-ray" => "8f1-IAD" }, body: %({"status":"ok"}))
    stub_request(:get, "https://dam.example.org/health").to_return(status: status, headers: headers, body: body)
  end

  def line = described_class.check.lines.last

  it "takes the domain from APP_URL and the port from HTTP_PORT" do
    through_tunnel do
      expect(described_class.domain).to eq("dam.example.org")
      expect(described_class.service).to eq("http://localhost:8080")
    end
  end

  it "uses port 80 when HTTP_PORT isn't set" do
    through_tunnel(port: nil) { expect(described_class.service).to eq("http://localhost:80") }
  end

  it "describes the network address when cloudflared runs on another machine" do
    through_tunnel(connector: "remote") do
      expect(described_class.connector).to eq("remote")
      expect(described_class.service).to eq("port 8080 on this machine's network address")
    end
  end

  describe ".check" do
    it "passes when D-cubby answers through Cloudflare" do
      stub_site
      through_tunnel do
        result = described_class.check
        expect(result.ok).to be(true)
        expect(result.lines).to eq([ "dam.example.org answers through Cloudflare (tunnel to http://localhost:8080).",
                                     "Cloudflare doesn't keep copies of D-cubby's API answers." ])
      end
    end

    it "fails when Cloudflare keeps copies of API answers" do
      stub_site
      stub_cache_probe(cached: true)
      through_tunnel do
        result = described_class.check
        expect(result.ok).to be(false)
        expect(result.lines.last).to include("keeps copies of D-cubby's API answers (/api/v1/cache_probe/…: HIT)")
          .and include("hostname dam.example.org that bypasses the cache").and include("purge")
      end
    end

    it "doesn't ask the probe when the site doesn't answer" do
      stub_site(status: 502, body: "Bad Gateway")
      through_tunnel { expect(described_class.check.lines.size).to eq(1) }
      expect(a_request(:get, %r{/api/v1/cache_probe/})).not_to have_been_made
    end

    it "fails when the domain doesn't go through Cloudflare" do
      stub_site(headers: {})
      through_tunnel { expect(line).to include("Add it to your tunnel as a public hostname with the service http://localhost:8080") }
    end

    it "explains a tunnel that isn't running (error 1033)" do
      stub_site(status: 530, body: "error code: 1033")
      through_tunnel { expect(line).to include("error 1033").and include("cloudflared is running") }
    end

    it "explains a tunnel that can't reach D-cubby (502)" do
      stub_site(status: 502, body: "Bad Gateway")
      through_tunnel { expect(line).to include("error 502").and include("is http://localhost:8080") }
    end

    it "explains a 502 from a tunnel on another machine" do
      stub_site(status: 502, body: "Bad Gateway")
      through_tunnel(connector: "remote") do
        expect(line).to include("error 502").and include("reverse proxy").and include("port 8080 on this machine's network address")
        expect(line).not_to include("host.docker.internal")
      end
    end

    it "points at the tunnel's machine when a remote tunnel isn't running (error 1033)" do
      stub_site(status: 530, body: "error code: 1033")
      through_tunnel(connector: "remote") { expect(line).to include("cloudflared is running on the tunnel's machine") }
    end

    it "explains a tunnel without a route for the domain (cloudflared's 404)" do
      stub_site(status: 404, body: "")
      through_tunnel { expect(line).to include("doesn't send dam.example.org to D-cubby") }
    end

    it "explains when Cloudflare's security settings block the server's own test" do
      stub_site(status: 403, headers: { "cf-ray" => "a6d1-MIA" }, body: "error code: 1006")
      stub_request(:get, "https://dam.example.org/cdn-cgi/trace").to_return(body: "ip=203.0.113.9\n")
      through_tunnel { expect(line).to include("refused this server's own test").and include("203.0.113.9") }
    end

    it "explains a domain with no DNS record" do
      stub_request(:get, "https://dam.example.org/health")
        .to_raise(Socket::ResolutionError.new("getaddrinfo(3): Name or service not known"))
      through_tunnel do
        expect(line).to start_with("dam.example.org has no DNS record.")
          .and include("public hostname with the service http://localhost:8080")
          .and include("cfargotunnel.com").and include("30 minutes")
      end
    end

    [ 520, 521, 522, 523, 525, 526 ].each do |code|
      it "explains Cloudflare going to a server's address instead of the tunnel (#{code})" do
        stub_site(status: code, headers: { "cf-ray" => "a724-MIA" }, body: "")
        through_tunnel do
          expect(line).to include("error #{code}").and include("A or AAAA record")
            .and include("delete the A and AAAA records for dam.example.org")
          expect(line).not_to include("security settings")
        end
      end
    end

    it "fails when the site can't be reached" do
      stub_request(:get, "https://dam.example.org/health").to_timeout
      through_tunnel { expect(line).to start_with("Couldn't open https://dam.example.org/health") }
    end
  end

  describe "Integrations" do
    it "reports the tunnel's domain and port, and runs its check" do
      stub_site
      through_tunnel do
        expect(Integrations.status[:tunnel]).to eq(configured: true, domain: "dam.example.org", port: 8080, connector: "local")
        expect(Integrations.check("tunnel").ok).to be(true)
      end
    end

    it "says when cloudflared runs on another machine" do
      through_tunnel(connector: "remote") { expect(Integrations.status[:tunnel][:connector]).to eq("remote") }
    end

    it "isn't configured without a tunnel" do
      with_env("CADDY_TLS" => "cloudflare") { expect(Integrations.status[:tunnel]).to eq(configured: false) }
    end
  end

  describe "network drops" do
    it "are limited to 100 MB a file through a tunnel" do
      through_tunnel { expect(NetworkDrops.max_file_mb).to eq(100) }
    end

    it "are limited behind the proxy without a drop address, not with one" do
      with_env("CADDY_TLS" => "cloudflare", "DROP_ADDRESS" => nil) { expect(NetworkDrops.max_file_mb).to eq(100) }
      with_env("CADDY_TLS" => "cloudflare", "DROP_ADDRESS" => "drop.example.org") { expect(NetworkDrops.max_file_mb).to be_nil }
    end

    it "aren't limited otherwise" do
      with_env("CADDY_TLS" => "auto") { expect(NetworkDrops.max_file_mb).to be_nil }
    end
  end
end
