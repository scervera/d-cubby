# Daily, behind Cloudflare's proxy: emails the owner and admins as the Origin Certificate's
# end comes near (CloudflareOrigin::REMINDER_DAYS), and every day once it has ended, because
# Cloudflare then shows visitors error 526 instead of D-cubby.
class OriginCertificateJob < ApplicationJob
  queue_as :default

  def perform
    return unless CloudflareOrigin.enabled? && Integrations.smtp_enabled?

    days = CloudflareOrigin.days_left
    return if days.nil?
    return unless days.negative? || CloudflareOrigin::REMINDER_DAYS.include?(days)

    SystemMailer.origin_certificate_ending(days).deliver_now
  end
end
