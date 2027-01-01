# Read-only view of the infrastructure settings in .env (written by install.sh), and live
# checks for each. Shared by GET /api/v1/system/status, POST /api/v1/system/checks/:name
# and `bin/rails d_cubby:check:<name>`.
#
# Statuses never include secrets: only whether something is configured, plus a provider
# or host name.
module Integrations
  NAMES = %w[storage smtp sms ai faces backups offsite cloudflare tunnel].freeze

  Result = Struct.new(:ok, :message, keyword_init: true) do
    def as_json(*) = { ok: ok, message: message }

    # The line `dcubby check` prints: "OK   name: message", with each further line of the
    # message indented under the first, past the OK/FAIL column.
    def to_line(name)
      "#{ok ? 'OK  ' : 'FAIL'} #{name}: #{message.to_s.gsub("\n", "\n     ")}"
    end
  end

  module_function

  def status
    {
      storage: storage_status,
      smtp: smtp_status,
      sms: sms_status,
      ai: ai_status,
      faces: faces_status,
      backups: backups_status,
      offsite: offsite_status,
      cloudflare: cloudflare_status,
      tunnel: tunnel_status
    }
  end

  # Options are for the checks that send something (smtp and sms take `to:`).
  def check(name, **options)
    raise ArgumentError, "unknown check #{name}" unless NAMES.include?(name.to_s)

    begin
      "Integrations::#{name.to_s.camelize}Check".constantize.new(**options).call
    rescue StandardError => e
      # Libraries' errors too (the mail gem raises ArgumentError for a missing password).
      Result.new(ok: false, message: "#{e.class}: #{e.message}")
    end
  end

  def storage_provider = ENV.fetch("STORAGE_PROVIDER", "local")

  def smtp_enabled? = ENV["SMTP_HOST"].present?

  def storage_status
    if storage_provider == "s3"
      { configured: ENV["S3_BUCKET"].present?, provider: "s3", bucket: ENV["S3_BUCKET"],
        endpoint: ENV["S3_ENDPOINT"].presence || "AWS S3", region: ENV["S3_REGION"] }
    else
      { configured: true, provider: "local" }
    end
  end

  def smtp_status
    { configured: smtp_enabled?, host: ENV["SMTP_HOST"].presence, port: ENV["SMTP_PORT"].presence&.to_i,
      from: ENV["SMTP_FROM"].presence }
  end

  def sms_status
    { configured: Sms.enabled?, provider: Sms.provider, from: ENV["SMS_FROM"].presence,
      country_codes: (Sms.country_codes.map { |code| "+#{code}" }.join(", ") if Sms.provider),
      missing: Sms.missing_settings.join(", ").presence }
  end

  def ai_status
    configured = Dam.ai_tagging_enabled?
    provider = Dam::Ai::Providers.current if configured
    { configured: configured, provider: provider&.name&.to_s, model: provider&.model }
  rescue Dam::Ai::Providers::ConfigurationError => e
    { configured: false, provider: nil, model: nil, error: e.message }
  end

  # The folder as it is on the server (the container sees it at /backups).
  def backups_status
    { configured: Backups.configured?, folder: (ENV["BACKUP_HOST_PATH"].presence || Backups.path if Backups.configured?) }
  end

  # Where off-site copies go: host, bucket and prefix, never the keys.
  def offsite_status
    { configured: Backups::Offsite.configured?, location: Backups::Offsite.location }
  end

  # Behind Cloudflare's proxy: the domain, the drop folder address and when the certificate
  # ends (warning: true within CloudflareOrigin::WARN_DAYS of that).
  def cloudflare_status
    return { configured: false } unless CloudflareOrigin.enabled?

    days = CloudflareOrigin.days_left
    { configured: true, domain: CloudflareOrigin.domain, drop_address: CloudflareOrigin.drop_address,
      certificate_ends: CloudflareOrigin.ends_at&.to_date&.iso8601,
      certificate_warning: days.nil? || days <= CloudflareOrigin::WARN_DAYS }
  end

  # Through a Cloudflare Tunnel: the domain, the port the tunnel sends to, and whether
  # cloudflared runs on this machine (local) or another one (remote).
  def tunnel_status
    return { configured: false } unless CloudflareTunnel.enabled?

    { configured: true, domain: CloudflareTunnel.domain, port: CloudflareTunnel.port.to_i,
      connector: CloudflareTunnel.connector }
  end

  def faces_status
    { configured: Dam.face_detection_enabled?, provider: Dam.face_detection_enabled? ? "aws_rekognition" : nil,
      region: (ENV.fetch("AWS_REGION", "us-east-1") if Dam.face_detection_enabled?) }
  end
end
