module Sms
  # Brevo's transactional texts, with the account's API key (not its SMTP key). Its sender is
  # a number in digits only (no "+"), or a name of up to 11 letters and digits where the
  # country allows one. Texts to the US and Canada need Brevo's approved toll-free number.
  class Brevo < HttpProvider
    private

    def build_request(to:, text:)
      json_request("https://api.brevo.com/v3/transactionalSMS/send",
                   sender: sender, recipient: to, content: text, type: "transactional", unicodeEnabled: !text.ascii_only?)
        .tap { |request| request["api-key"] = ENV["SMS_API_SECRET"] }
    end

    def sender
      from = ENV["SMS_FROM"].to_s.strip
      from.match?(/\A\+?[\d\s().\-]+\z/) ? from.delete("^0-9") : from
    end
  end
end
