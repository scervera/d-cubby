class EventMailer < ApplicationMailer
  # Keeps the addresses of invited people out of the log.
  class DeliveryJob < ActionMailer::MailDeliveryJob
    self.log_arguments = false
  end
  self.delivery_job = DeliveryJob

  # The code that confirms a guest's email address, in the language of the guest's page.
  def code(signup, code, locale)
    @signup = signup
    @code = code
    I18n.with_locale(locale) do
      mail(to: signup.email, subject: t(".subject", event: signup.event.name))
    end
  end

  # The invitation link and its QR code, for opening it on a phone. In the organization's
  # language: the invited people's own isn't known.
  def invitation(event, email)
    @event = event
    @org_name = event.organization.name
    attachments.inline["invitation-qr.png"] = { mime_type: "image/png", content: Events::QrCode.png(event.url) }
    I18n.with_locale(event.organization.default_locale) do
      mail(to: email, subject: t(".subject", event: event.name))
    end
  end
end
