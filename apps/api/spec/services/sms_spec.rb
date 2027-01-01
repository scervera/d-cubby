require "rails_helper"

RSpec.describe Sms do
  let(:settings) { { "SMS_FROM" => "+15550001111", "SMS_ACCOUNT_ID" => "AC1", "SMS_API_KEY" => "SK1", "SMS_API_SECRET" => "secret" } }

  def deliver(provider, **overrides)
    with_env(settings.merge("SMS_PROVIDER" => provider, **overrides)) { described_class.deliver(to: "+15551234567", text: "Hi") }
  end

  it "sends through Telnyx" do
    request = stub_request(:post, "https://api.telnyx.com/v2/messages")
              .with(body: { from: "+15550001111", to: "+15551234567", text: "Hi" }.to_json, headers: { "Authorization" => "Bearer secret" })
    deliver("telnyx")
    expect(request).to have_been_requested
  end

  it "sends through Twilio, from a number or a messaging service" do
    url = "https://api.twilio.com/2010-04-01/Accounts/AC1/Messages.json"
    number = stub_request(:post, url).with(body: { From: "+15550001111", To: "+15551234567", Body: "Hi" }, basic_auth: %w[SK1 secret])
    service = stub_request(:post, url).with(body: { MessagingServiceSid: "MG9", To: "+15551234567", Body: "Hi" })
    deliver("twilio")
    deliver("twilio", "SMS_FROM" => "MG9")
    expect([ number, service ]).to all(have_been_requested)
  end

  it "sends through Plivo" do
    request = stub_request(:post, "https://api.plivo.com/v1/Account/AC1/Message/")
              .with(body: { src: "+15550001111", dst: "+15551234567", text: "Hi" }.to_json, basic_auth: %w[AC1 secret])
    deliver("plivo")
    expect(request).to have_been_requested
  end

  it "sends through Brevo, from a number in digits or a sender name" do
    url = "https://api.brevo.com/v3/transactionalSMS/send"
    number = stub_request(:post, url).with(
      body: { sender: "15550001111", recipient: "+15551234567", content: "Hi", type: "transactional", unicodeEnabled: false }.to_json,
      headers: { "api-key" => "secret" }
    )
    name = stub_request(:post, url).with(body: hash_including(sender: "Acme", content: "Café", unicodeEnabled: true))
    deliver("brevo")
    with_env(settings.merge("SMS_PROVIDER" => "brevo", "SMS_FROM" => "Acme")) { described_class.deliver(to: "+15551234567", text: "Café") }
    expect([ number, name ]).to all(have_been_requested)
  end

  it "says why the provider refused, in its words, without phone numbers" do
    stub_request(:post, "https://api.telnyx.com/v2/messages").to_return(status: 400, body: {
      errors: [ { code: "40305", title: "Invalid 'from' address", detail: "+1 555 000 1111 isn't enabled for messaging." } ]
    }.to_json)
    expect { deliver("telnyx") }.to raise_error(Sms::Error) { |error|
      expect(error.message).to eq("The text message provider refused the message (HTTP 400: 40305 Invalid 'from' address [number] isn't enabled for messaging.)")
      expect(error.reason).not_to include("555")
    }

    stub_request(:post, %r{api\.twilio\.com}).to_return(status: 400, body: { code: 21_608, message: "The number +15551234567 is unverified." }.to_json)
    expect { deliver("twilio") }.to raise_error(Sms::Error, /21608 The number \[number\] is unverified/)

    stub_request(:post, %r{api\.brevo\.com}).to_return(status: 400, body: { code: "invalid_parameter", message: "Invalid recipient +15551234567" }.to_json)
    expect { deliver("brevo") }.to raise_error(Sms::Error, /invalid_parameter Invalid recipient \[number\]/)

    stub_request(:post, %r{api\.plivo\.com}).to_return(status: 401, body: "<html>Unauthorized</html>")
    expect { deliver("plivo") }.to raise_error(Sms::Error, "The text message provider refused the message (HTTP 401)")
  end

  it "is off until every setting is there" do
    with_env(settings.merge("SMS_PROVIDER" => "twilio", "SMS_API_KEY" => nil)) do
      expect(described_class).not_to be_enabled
      expect(Integrations.check("sms").message).to include("SMS_API_KEY")
    end
    with_env(settings.merge("SMS_PROVIDER" => "brevo", "SMS_ACCOUNT_ID" => nil, "SMS_API_KEY" => nil)) do
      expect(described_class).to be_enabled
    end
    with_env("SMS_PROVIDER" => nil) { expect(described_class).not_to be_enabled }
  end

  it "tells System status what's set up, without the secrets" do
    with_env("SMS_PROVIDER" => "twilio", "SMS_FROM" => "+15550001111", "SMS_ACCOUNT_ID" => "AC1", "SMS_API_KEY" => nil,
             "SMS_API_SECRET" => "hush", "SMS_COUNTRY_CODES" => "1, 44") do
      status = Integrations.sms_status
      expect(status).to eq(configured: false, provider: "twilio", from: "+15550001111", country_codes: "+1, +44", missing: "SMS_API_KEY")
      expect(status.to_s).not_to include("hush", "AC1")
    end
    with_env("SMS_PROVIDER" => nil) { expect(Integrations.sms_status).to include(configured: false, country_codes: nil, missing: nil) }
  end

  it "reads phone numbers" do
    with_env("SMS_COUNTRY_CODES" => nil) do
      expect(described_class.normalize_number("(555) 123-4567")).to eq("+15551234567")
      expect(described_class.normalize_number("+39 06 1234 5678")).to eq("+390612345678")
      expect(described_class.normalize_number("call me")).to be_nil
      expect(described_class.allowed_number?("+390612345678")).to be(false)
    end
    with_env("SMS_COUNTRY_CODES" => "39, +509") do
      expect(described_class.normalize_number("5551234567")).to be_nil
      expect(described_class.allowed_number?("+50934101234")).to be(true)
    end
  end
end
