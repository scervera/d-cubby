class SystemMailer < ApplicationMailer
  def test_email(to)
    @org_name = Organization.current&.name || "D-cubby"
    mail(to: to, subject: "D-cubby test email")
  end

  # To the owner and admins, as the Cloudflare Origin Certificate's end comes near.
  def origin_certificate_ending(days_left)
    @org_name = Organization.current&.name || "D-cubby"
    @days_left = days_left
    @domain = CloudflareOrigin.domain
    @ends_on = CloudflareOrigin.ends_at.to_date
    recipients = User.active.where(role: %w[owner admin]).pluck(:email)
    return if recipients.empty?

    subject = days_left.negative? ? "D-cubby's Cloudflare certificate has ended (#{@org_name})" : "D-cubby's Cloudflare certificate ends in #{days_left} days (#{@org_name})"
    mail(to: recipients, subject: subject)
  end
end
