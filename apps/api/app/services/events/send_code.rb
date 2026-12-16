module Events
  # Sends a signup its code by text or email, within the limits. It sends right away rather
  # than in a job: the guest is waiting, and a job would store the code in the database.
  class SendCode
    Result = Struct.new(:ok, :reason, keyword_init: true)

    def self.call(signup, ip:)
      return Result.new(ok: false, reason: :limited) unless CodeLimits.claim(event: signup.event, contact: signup.contact, ip: ip)

      code = signup.issue_code!
      if signup.channel == "sms"
        Sms.deliver(to: signup.mobile, text: "#{code} is your code for #{signup.event.name.truncate(60)}. It works for 10 minutes. Reply STOP to opt out.")
      else
        EventMailer.code(signup, code).deliver_now
      end
      Result.new(ok: true)
    rescue Sms::Error, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError => e
      # The provider's message can quote the number, so only the kind of error is logged.
      Rails.logger.error "Event #{signup.event_id}: couldn't send a code by #{signup.channel} (#{e.class}#{" #{e.status}" if e.is_a?(Sms::Error)})"
      Result.new(ok: false, reason: :not_sent)
    end
  end
end
