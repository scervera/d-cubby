require "rails_helper"

RSpec.describe Integrations::SmtpCheck do
  it "says a login needs its password, instead of failing in the mail library" do
    with_env("SMTP_HOST" => "smtp-relay.brevo.com", "SMTP_USERNAME" => "abc@smtp-brevo.com", "SMTP_PASSWORD" => "") do
      result = Integrations.check("smtp", to: "you@example.com")
      expect(result.ok).to be(false)
      expect(result.message).to include("SMTP_PASSWORD is empty")
    end
  end

  it "reports a library's error as a failed check" do
    allow(SystemMailer).to receive(:test_email).and_raise(ArgumentError, "SMTP-AUTH requested but missing secret phrase")
    with_env("SMTP_HOST" => "smtp.example.org", "SMTP_USERNAME" => nil, "SMTP_PASSWORD" => nil) do
      expect(Integrations.check("smtp", to: "you@example.com")).to have_attributes(ok: false, message: "ArgumentError: SMTP-AUTH requested but missing secret phrase")
    end
  end

  it "still refuses a check that doesn't exist" do
    expect { Integrations.check("pigeons") }.to raise_error(ArgumentError, /unknown check/)
  end
end
