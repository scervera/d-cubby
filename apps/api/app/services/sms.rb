# Text messages, through the provider in .env:
#   SMS_PROVIDER        telnyx, twilio, plivo or brevo
#   SMS_FROM            the sending number, like +15551234567 (Twilio: or a Messaging Service SID;
#                       Brevo: or a sender name of up to 11 letters and digits)
#   SMS_ACCOUNT_ID      Twilio: Account SID; Plivo: Auth ID
#   SMS_API_KEY         Twilio: API key SID
#   SMS_API_SECRET      Telnyx: API key; Twilio: API key secret; Plivo: Auth Token; Brevo: API key
#   SMS_COUNTRY_CODES   countries to text, comma-separated (default 1: US, Canada, Caribbean)
module Sms
  # The provider refused a message. Has the HTTP status and the provider's reason (its error
  # code and words), with phone numbers taken out; never the whole response.
  class Error < StandardError
    attr_reader :status, :reason

    def initialize(message, status: nil, reason: nil)
      @status = status
      @reason = reason
      super(message)
    end
  end

  PROVIDERS = {
    "telnyx" => { class_name: "Sms::Telnyx", needs: %w[SMS_FROM SMS_API_SECRET] },
    "twilio" => { class_name: "Sms::Twilio", needs: %w[SMS_FROM SMS_ACCOUNT_ID SMS_API_KEY SMS_API_SECRET] },
    "plivo" => { class_name: "Sms::Plivo", needs: %w[SMS_FROM SMS_ACCOUNT_ID SMS_API_SECRET] },
    "brevo" => { class_name: "Sms::Brevo", needs: %w[SMS_FROM SMS_API_SECRET] }
  }.freeze

  module_function

  def provider = ENV["SMS_PROVIDER"].to_s.strip.downcase.presence

  # Settings the chosen provider still needs, by name.
  def missing_settings
    PROVIDERS.dig(provider, :needs).to_a.select { |name| ENV[name].blank? }
  end

  def enabled? = PROVIDERS.key?(provider) && missing_settings.empty?

  def deliver(to:, text:)
    raise Error, "Text messages aren't set up" unless enabled?

    PROVIDERS.dig(provider, :class_name).constantize.new.deliver(to: to, text: text)
  end

  # "+15551234567", or nil when it isn't a phone number. Ten digits without a country code
  # are read as a US or Canadian number, if the server texts those.
  def normalize_number(number)
    number = number.to_s.gsub(/[\s().\-]/, "")
    number = "+1#{number}" if number.match?(/\A\d{10}\z/) && country_codes.include?("1")
    number if number.match?(/\A\+[1-9]\d{7,14}\z/)
  end

  def allowed_number?(number) = country_codes.any? { |code| number.start_with?("+#{code}") }

  def country_codes = ENV["SMS_COUNTRY_CODES"].to_s.scan(/\d+/).presence || [ "1" ]
end
