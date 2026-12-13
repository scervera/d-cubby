require "rails_helper"

RSpec.describe Backups::SettingsFile do
  it "lists the same keys that install.sh writes to .env" do
    install_sh = Rails.root.join("../../install.sh").read
    installer_keys = install_sh[/^KEYS="(.*?)"/m, 1].split

    expect(described_class.keys).to match_array(installer_keys)
  end

  it "rebuilds .env from the environment, for those keys only" do
    env = { "SECRET_KEY_BASE" => "abc123", "SMTP_HOST" => "smtp.example.org", "PATH" => "/usr/bin" }

    rendered = described_class.render(env)

    expect(rendered).to include("SECRET_KEY_BASE='abc123'\n", "SMTP_HOST='smtp.example.org'\n", "BACKUP_PASSPHRASE=''\n")
    expect(rendered).not_to match(/^PATH=/)
    expect(rendered).to start_with("# D-cubby settings, saved by a backup on")
  end
end
