require "rails_helper"

RSpec.describe CloudflareOrigin do
  # A certificate signed by a stand-in for Cloudflare's Origin CA (same issuer name).
  def origin_cert(names: %w[*.example.org example.org], days: 365, issuer_ou: "CloudFlare Origin SSL Certificate Authority")
    ca_key = OpenSSL::PKey::RSA.new(2048)
    key = OpenSSL::PKey::RSA.new(2048)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = rand(1..1_000_000)
    cert.subject = OpenSSL::X509::Name.parse("/O=CloudFlare, Inc./CN=CloudFlare Origin Certificate")
    cert.issuer = OpenSSL::X509::Name.parse("/C=US/O=CloudFlare, Inc./OU=#{issuer_ou}")
    cert.public_key = key.public_key
    cert.not_before = Time.current - 1.day
    cert.not_after = Time.current + days.days
    ext = OpenSSL::X509::ExtensionFactory.new
    cert.add_extension(ext.create_extension("subjectAltName", names.map { |n| "DNS:#{n}" }.join(",")))
    cert.sign(ca_key, OpenSSL::Digest.new("SHA256"))
    Base64.strict_encode64(cert.to_pem)
  end

  def behind_cloudflare(cert: origin_cert, drop: nil, &)
    with_env("CADDY_TLS" => "cloudflare", "CADDY_SITE_ADDRESS" => "dam.example.org",
             "CLOUDFLARE_ORIGIN_CERT" => cert, "DROP_ADDRESS" => drop, &)
  end

  def stub_site(status: 200, headers: { "cf-ray" => "8f1-IAD" }, body: %({"status":"ok"}))
    stub_request(:get, "https://dam.example.org/health").to_return(status: status, headers: headers, body: body)
  end

  describe ".certificate_problem" do
    it "accepts an Origin Certificate whose wildcard covers the domain" do
      behind_cloudflare { expect(described_class.certificate_problem).to be_nil }
    end

    it "refuses a certificate for another domain" do
      behind_cloudflare(cert: origin_cert(names: %w[other.org])) do
        expect(described_class.certificate_problem).to eq("The certificate is for other.org, not dam.example.org.")
      end
    end

    it "refuses a certificate from another authority" do
      behind_cloudflare(cert: origin_cert(issuer_ou: "Some CA")) do
        expect(described_class.certificate_problem).to include("isn't a Cloudflare Origin Certificate")
      end
    end

    it "refuses an ended certificate" do
      behind_cloudflare(cert: origin_cert(days: -2)) do
        expect(described_class.certificate_problem).to start_with("The certificate ended on")
      end
    end

    it "says when there is none" do
      behind_cloudflare(cert: nil) { expect(described_class.certificate_problem).to include("no readable Origin Certificate") }
    end
  end

  describe ".check" do
    it "passes when the site answers through Cloudflare" do
      stub_site
      behind_cloudflare do
        result = described_class.check
        expect(result.ok).to be(true)
        expect(result.lines.last(2)).to eq([ "dam.example.org answers through Cloudflare.",
                                             "Cloudflare doesn't keep copies of D-cubby's API answers." ])
      end
    end

    it "fails when Cloudflare keeps copies of API answers" do
      stub_site
      stub_cache_probe(cached: true)
      behind_cloudflare do
        result = described_class.check
        expect(result.ok).to be(false)
        expect(result.lines.last).to include("keeps copies of D-cubby's API answers")
      end
    end

    it "warns, without failing, within 30 days of the certificate's end" do
      stub_site
      behind_cloudflare(cert: origin_cert(days: 20)) do
        result = described_class.check
        expect(result.ok).to be(true)
        expect(result.lines.first).to include("Make a new one soon")
      end
    end

    it "fails when the record isn't proxied" do
      stub_site(headers: {})
      behind_cloudflare { expect(described_class.check.lines.last).to include("set its record to Proxied") }
    end

    it "recognizes Flexible SSL by the redirect to itself" do
      stub_site(status: 301, headers: { "cf-ray" => "1", "location" => "https://dam.example.org/health" })
      behind_cloudflare do
        result = described_class.check
        expect(result.ok).to be(false)
        expect(result.lines.last).to include("Flexible")
      end
    end

    it "explains error 526" do
      stub_site(status: 526, headers: { "cf-ray" => "1" })
      behind_cloudflare { expect(described_class.check.lines.last).to include("error 526") }
    end

    it "explains when Cloudflare's security settings block the server's own test" do
      stub_site(status: 403, headers: { "cf-ray" => "a6d1-MIA" }, body: "error code: 1006")
      stub_request(:get, "https://dam.example.org/cdn-cgi/trace").to_return(body: "fl=1\nip=203.0.113.9\nts=1\n")
      behind_cloudflare do
        result = described_class.check
        expect(result.ok).to be(false)
        expect(result.lines.last).to include("refused this server's own test (HTTP 403, Cloudflare error 1006, Ray ID a6d1-MIA)")
        expect(result.lines.last).to include("this server's address, 203.0.113.9")
      end
    end

    it "reads the error code from Cloudflare's HTML block page, without the address when the trace fails" do
      stub_site(status: 403, headers: { "cf-ray" => "1" }, body: %(<span class="cf-error-code">1020</span>))
      stub_request(:get, "https://dam.example.org/cdn-cgi/trace").to_return(status: 403)
      behind_cloudflare do
        line = described_class.check.lines.last
        expect(line).to include("Cloudflare error 1020")
        expect(line).to include("skips security for this server's address, or turn off Bot Fight Mode")
      end
    end

    it "fails when the site can't be reached" do
      stub_request(:get, "https://dam.example.org/health").to_timeout
      behind_cloudflare { expect(described_class.check.lines.last).to start_with("Couldn't open https://dam.example.org/health") }
    end

    context "with a drop address" do
      before { stub_site }

      it "passes when it reaches this server directly" do
        stub_request(:get, "https://drop.example.org/").to_return(status: 308, headers: { "location" => "https://dam.example.org/" })
        behind_cloudflare(drop: "drop.example.org") do
          result = described_class.check
          expect(result.ok).to be(true)
          expect(result.lines.last).to include("reaches this server directly")
        end
      end

      it "fails when it goes through Cloudflare" do
        stub_request(:get, "https://drop.example.org/").to_return(status: 308, headers: { "cf-ray" => "1", "location" => "https://dam.example.org/" })
        behind_cloudflare(drop: "drop.example.org") do
          result = described_class.check
          expect(result.ok).to be(false)
          expect(result.lines.last).to include("DNS only")
        end
      end

      it "fails when something else answers" do
        stub_request(:get, "https://drop.example.org/").to_return(status: 200)
        behind_cloudflare(drop: "drop.example.org") { expect(described_class.check.lines.last).to include("not as this D-cubby server") }
      end
    end
  end

  describe "the drop folder address" do
    let(:folder) { instance_double(Dam::WatchedFolder, dav_slug: "photos-1a2b") }

    it "is used for WebDAV addresses behind Cloudflare" do
      behind_cloudflare(drop: "drop.example.org") do
        expect(NetworkDrops.dav_url(folder)).to eq("https://drop.example.org/dav/photos-1a2b/")
      end
    end

    it "is ignored when the server isn't behind Cloudflare" do
      with_env("CADDY_TLS" => "auto", "DROP_ADDRESS" => "drop.example.org", "APP_URL" => "https://dam.example.org") do
        expect(NetworkDrops.dav_url(folder)).to eq("https://dam.example.org/dav/photos-1a2b/")
      end
    end
  end

  describe "status" do
    it "shows the domain, the drop address and the certificate's end" do
      behind_cloudflare(drop: "drop.example.org", cert: origin_cert(days: 100)) do
        status = Integrations.status[:cloudflare]
        expect(status).to include(configured: true, domain: "dam.example.org", drop_address: "drop.example.org",
                                  certificate_ends: (Time.current + 100.days).to_date.iso8601, certificate_warning: false)
      end
    end

    it "is not configured otherwise" do
      with_env("CADDY_TLS" => nil) { expect(Integrations.status[:cloudflare]).to eq(configured: false) }
    end
  end

  describe OriginCertificateJob do
    before { create_user(role: "owner") }

    around { |example| with_env("SMTP_HOST" => "smtp.example.org") { example.run } }

    it "emails the admins on a reminder day" do
      # 14 whole days left, a few hours short of 15.
      behind_cloudflare(cert: origin_cert(days: 15)) do
        expect { described_class.perform_now }.to change { ActionMailer::Base.deliveries.size }.by(1)
      end
      expect(ActionMailer::Base.deliveries.last.subject).to include("ends in")
    end

    it "stays quiet on other days" do
      behind_cloudflare(cert: origin_cert(days: 40)) do
        expect { described_class.perform_now }.not_to(change { ActionMailer::Base.deliveries.size })
      end
    end

    it "emails every day once the certificate has ended" do
      behind_cloudflare(cert: origin_cert(days: -3)) do
        expect { described_class.perform_now }.to change { ActionMailer::Base.deliveries.size }.by(1)
      end
      expect(ActionMailer::Base.deliveries.last.subject).to include("has ended")
    end
  end
end
