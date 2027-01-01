module Sms
  class Plivo < HttpProvider
    private

    def build_request(to:, text:)
      account = ERB::Util.url_encode(ENV["SMS_ACCOUNT_ID"])
      json_request("https://api.plivo.com/v1/Account/#{account}/Message/", src: ENV["SMS_FROM"], dst: to, text: text)
        .tap { |request| request.basic_auth(ENV["SMS_ACCOUNT_ID"], ENV["SMS_API_SECRET"]) }
    end
  end
end
