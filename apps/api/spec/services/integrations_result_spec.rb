require "rails_helper"

RSpec.describe Integrations::Result do
  it "prints a one-line result after OK or FAIL" do
    expect(described_class.new(ok: true, message: "Wrote a test object").to_line("storage"))
      .to eq("OK   storage: Wrote a test object")
    expect(described_class.new(ok: false, message: "No key").to_line("ai")).to eq("FAIL ai: No key")
  end

  it "indents each further line of the message past the OK/FAIL column" do
    result = described_class.new(ok: true, message: "dam.example.org answers through Cloudflare.\nCloudflare doesn't keep copies.")
    expect(result.to_line("tunnel")).to eq("OK   tunnel: dam.example.org answers through Cloudflare.\n     Cloudflare doesn't keep copies.")
  end
end
