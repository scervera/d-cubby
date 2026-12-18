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

      raise Error.new("The text message provider refused the message (HTTP #{response.code})", status: response.code.to_i)
    end

    private

    def json_request(url, body)
      Net::HTTP::Post.new(URI(url), "Content-Type" => "application/json").tap { |request| request.body = body.to_json }
    end
  end
end
