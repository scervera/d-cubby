module Events
  # Sends a signup its code by text or email, within the limits. It sends right away rather
  # than in a job: the guest is waiting, and a job would store the code in the database.
  class SendCode
    Result = Struct.new(:ok, :reason, keyword_init: true)

    # locale: the language of the guest's page; anything else gives the organization's.
    def self.call(signup, ip:, locale: nil)
      return Result.new(ok: false, reason: :limited) unless CodeLimits.claim(event: signup.event, contact: signup.contact, ip: ip)

      code = signup.issue_code!
      locale = Organization::LOCALES.include?(locale) ? locale : signup.event.organization.default_locale
      if signup.channel == "sms"
        text = I18n.t("events.code_text", code: code, event: signup.event.name.truncate(60), locale: locale)
        Sms.deliver(to: signup.mobile, text: text)
      else
        EventMailer.code(signup, code, locale).deliver_now
      end
      Result.new(ok: true)
    rescue Sms::Error, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError => e
      # The provider's message can quote the number, so only the kind of error is logged.
      Rails.logger.error "Event #{signup.event_id}: couldn't send a code by #{signup.channel} (#{e.class}#{" #{e.status} #{e.reason}".rstrip if e.is_a?(Sms::Error)})"
      Result.new(ok: false, reason: :not_sent)
    end
  end
end
