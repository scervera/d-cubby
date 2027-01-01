module Integrations
  # Sends a test text to `to`. Without one, only checks that the settings are complete.
  class SmsCheck
    def initialize(to: nil)
      @to = to
    end

    def call
      return Result.new(ok: false, message: "Text messages are not configured (SMS_PROVIDER is empty)") if Sms.provider.nil?
      unless Sms::PROVIDERS.key?(Sms.provider)
        return Result.new(ok: false, message: "SMS_PROVIDER must be one of #{Sms::PROVIDERS.keys.join(', ')}")
      end
      return Result.new(ok: false, message: "Missing settings: #{Sms.missing_settings.join(', ')}") unless Sms.enabled?
      return Result.new(ok: true, message: "#{Sms.provider.capitalize} is set up (no test text sent)") if @to.blank?

      number = Sms.normalize_number(@to)
      return Result.new(ok: false, message: "#{@to} isn't a valid number. Include the country code.") unless number

      Sms.deliver(to: number, text: "This is a test text from D-cubby.")
      Result.new(ok: true, message: "#{Sms.provider.capitalize} accepted a test text to #{number}")
    end
  end
end
