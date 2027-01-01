module Sms
  class Telnyx < HttpProvider
    private

    def build_request(to:, text:)
      json_request("https://api.telnyx.com/v2/messages", from: ENV["SMS_FROM"], to: to, text: text)
        .tap { |request| request["Authorization"] = "Bearer #{ENV['SMS_API_SECRET']}" }
    end
  end
end
