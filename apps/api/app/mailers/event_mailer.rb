class EventMailer < ApplicationMailer
  # Keeps the addresses of invited people out of the log.
  class DeliveryJob < ActionMailer::MailDeliveryJob
    self.log_arguments = false
  end
  self.delivery_job = DeliveryJob

  # The code that confirms a guest's email address.
  def code(signup, code)
    @signup = signup
    @code = code
    mail(to: signup.email, subject: "Your code for #{signup.event.name}")
  end

  # The invitation link and its QR code, for opening it on a phone.
  def invitation(event, email)
    @event = event
    @org_name = event.organization.name
    attachments.inline["invitation-qr.png"] = { mime_type: "image/png", content: Events::QrCode.png(event.url) }
    mail(to: email, subject: "Share your photos and videos: #{event.name}")
  end
end
