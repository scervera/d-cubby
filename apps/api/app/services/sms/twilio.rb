module Sms
  class Twilio < HttpProvider
    private

    def build_request(to:, text:)
      from = ENV["SMS_FROM"]
      sender = from.start_with?("MG") ? { "MessagingServiceSid" => from } : { "From" => from }
      account = ERB::Util.url_encode(ENV["SMS_ACCOUNT_ID"])
      Net::HTTP::Post.new(URI("https://api.twilio.com/2010-04-01/Accounts/#{account}/Messages.json")).tap do |request|
        request.basic_auth(ENV["SMS_API_KEY"], ENV["SMS_API_SECRET"])
        request.set_form_data(sender.merge("To" => to, "Body" => text))
      end
    end
  end
end
