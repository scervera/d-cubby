require "rails_helper"

RSpec.describe Backups::SettingsCrypto do
  let(:settings) { "SECRET_KEY_BASE='abc'\nSMTP_PASSWORD='p@ss wörd'\n" }
  let(:passphrase) { "correct horse battery staple" }

  it "opens with the passphrase it was locked with" do
    document = described_class.encrypt(settings, passphrase)

    expect(described_class.decrypt(document, passphrase)).to eq(settings)
  end

  it "doesn't hold the settings in readable form, and says what it is" do
    document = described_class.encrypt(settings, passphrase)
    parsed = JSON.parse(document)

    expect(document).not_to include("SECRET_KEY_BASE")
    expect(parsed).to include("format" => "d-cubby-settings", "version" => 1)
    expect(parsed["note"]).to include("there is no reset")
    expect(parsed["kdf"]).to include("name" => "scrypt", "N" => 2**17)
  end

  it "uses a fresh salt and IV each time" do
    expect(described_class.encrypt(settings, passphrase)).not_to eq(described_class.encrypt(settings, passphrase))
  end

  it "refuses a wrong passphrase" do
    document = described_class.encrypt(settings, passphrase)

    expect { described_class.decrypt(document, "correct horse battery stapler") }.to raise_error(described_class::WrongPassphrase)
  end

  it "refuses a file that was changed" do
    parsed = JSON.parse(described_class.encrypt(settings, passphrase))
    data = Base64.strict_decode64(parsed["data"])
    data[0] = (data[0].ord ^ 1).chr
    parsed["data"] = Base64.strict_encode64(data)

    expect { described_class.decrypt(parsed.to_json, passphrase) }.to raise_error(described_class::WrongPassphrase)
  end

  it "refuses something that isn't a settings file" do
    expect { described_class.decrypt("SECRET_KEY_BASE='abc'", passphrase) }.to raise_error(described_class::Error, /not a D-cubby settings file/)
    expect { described_class.decrypt({ format: "d-cubby-settings", version: 2 }.to_json, passphrase) }
      .to raise_error(described_class::Error, /newer D-cubby/)
  end

  it "won't encrypt without a passphrase" do
    expect { described_class.encrypt(settings, "") }.to raise_error(described_class::Error)
  end
end
