require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
# require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module DCubby
  # Set by the release build (docker build --build-arg APP_VERSION=...).
  VERSION = ENV.fetch("APP_VERSION", "0.1.0-dev")

  # Events (guests send photos and videos to be reviewed) are still being finished: off
  # unless EVENTS_ENABLED=true. Off, their routes don't exist and the web app hides them.
  def self.events_enabled?
    ENV["EVENTS_ENABLED"].to_s.strip.downcase == "true"
  end

  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # Guests' emails and texts are in their language (config/locales/events). Missing
    # strings fall back to English.
    config.i18n.available_locales = %w[en es pt ht fr de it]
    config.i18n.load_path += Dir[Rails.root.join("config/locales/**/*.yml")]
    config.i18n.fallbacks = [ :en ]
    config.active_job.queue_adapter = :solid_queue

    # STORAGE_PROVIDER=local|s3 (see config/storage.yml).
    config.active_storage.service = ENV.fetch("STORAGE_PROVIDER", "local") == "s3" ? :s3 : :local
    # Files are streamed through Rails rather than redirected to the storage service, so a
    # private bucket or a bundled MinIO never needs to be reachable from browsers.
    config.active_storage.resolve_model_to_route = :rails_storage_proxy
  end
end
