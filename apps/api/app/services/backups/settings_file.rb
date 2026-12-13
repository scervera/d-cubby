module Backups
  # The copy of .env in each backup. The containers never see the .env file, only its values
  # (Compose loads it with env_file), so the copy is rebuilt from them, for every key that
  # .env.example lists. Those are the keys install.sh writes; a spec keeps the two in step.
  module SettingsFile
    module_function

    # The image has .env.example at config/env.example (see the Dockerfile); a checkout has
    # it at the repository root.
    def example_path
      [ Rails.root.join("config/env.example"), Rails.root.join("../../.env.example") ].find(&:exist?) ||
        raise(Error, ".env.example is missing, so the settings can't be backed up")
    end

    def keys
      File.readlines(example_path).filter_map { |line| line[/\A([A-Z][A-Z0-9_]*)=/, 1] }.uniq
    end

    def render(env = ENV, time: Time.current)
      lines = keys.map { |key| "#{key}='#{env[key]}'" }
      [ "# D-cubby settings, saved by a backup on #{time.utc.strftime('%Y-%m-%d %H:%M UTC')}.",
        "# Keep this file private (it holds secrets).", *lines ].join("\n") + "\n"
    end
  end
end
