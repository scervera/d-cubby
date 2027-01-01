require "net/http"

module Sms
  # One HTTPS request per message; subclasses say where and what.
  class HttpProvider
    TIMEOUT = 10

    def deliver(to:, text:)
      request = build_request(to: to, text: text)
      response = Net::HTTP.start(request.uri.hostname, request.uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
        http.request(request)
      end
      return if response.is_a?(Net::HTTPSuccess)

      reason = self.class.reason(response.body)
      raise Error.new("The text message provider refused the message (HTTP #{response.code}#{": #{reason}" if reason})",
                      status: response.code.to_i, reason: reason)
    end

    # Why, in the provider's words: Telnyx {"errors": [{"code", "title", "detail"}]}, Twilio
    # and Brevo {"code", "message"}, Plivo {"error"}. Phone numbers are taken out, as the words can
    # quote them.
    def self.reason(body)
      json = JSON.parse(body.to_s)
      return unless json.is_a?(Hash)

      error = Array(json["errors"]).first
      text = if error.is_a?(Hash) then [ error["code"], error["title"], error["detail"] ]
      elsif json["message"] then [ json["code"], json["message"] ]
      else [ json["error"] ]
      end
      text.compact.join(" ").gsub(/\+?\d[\d\s().-]{6,}\d/, "[number]").squish.truncate(300).presence
    rescue JSON::ParserError
      nil
    end

    private

    def json_request(url, body)
      Net::HTTP::Post.new(URI(url), "Content-Type" => "application/json").tap { |request| request.body = body.to_json }
    end
  end
end
