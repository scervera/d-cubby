# Connects the dam gem to D-cubby. Every setting is described in the gem's
# lib/dam/configuration.rb.

# Asset URLs in API responses are absolute; they point at the public address (Caddy, or
# the Next.js dev server, which proxies /rails/active_storage to Rails).
ENV["ACTIVE_STORAGE_HOST"] ||= ENV["APP_URL"].presence&.chomp("/")

Dam.configure do |config|
  config.tenant_class = "Organization"
  config.user_class = "User"
  config.parent_controller = "Api::V1::BaseController"

  config.current_tenant = -> { Current.tenant }
  config.set_current_tenant = ->(tenant) { Current.tenant = tenant }
  config.current_user = -> { Current.user }
  config.set_current_user = ->(user) { Current.user = user }

  # Every token is looked up here: Authorization headers (Api::V1::BaseController and
  # GET /assets/:id/stream). <video> elements can't send headers; they get a short-lived URL
  # from GET /assets/:id/stream_url instead. Its stream token (?st=) outlives a revoked
  # login token until Dam.config.stream_token_ttl (2 hours); the default
  # stream_token_user, via find_tenant_user below, rejects disabled users right away.
  config.authenticate_token = ->(token) { AuthToken.authenticate(token) }
  config.tenant_for_request = ->(user, _request) { user.organization }

  config.find_tenant_user = ->(tenant, user_id) { tenant.users.active.find(user_id) }
  # Watched-folder imports belong to the owner.
  config.import_user_for = ->(tenant) { tenant.owner || tenant.users.active.order(:id).first }

  config.soft_delete_enabled = -> { true }
  config.asset_retention_days = -> { Organization.current&.retention_days || 30 }

  # "Download with watermark" stamps the organization's logo, with the settings from
  # Settings → Organization (GET /assets/:id/watermarked).
  config.watermark_for = ->(org) { org.watermark }

  config.serialize_user = ->(user) { { id: user.id, name: user.name, email: user.email } }
  config.serialize_tenant = ->(org) { { id: org.id, name: org.name } }

  # Solid Queue runs Dam::WatchedFolderSchedulerJob from config/recurring.yml.
  config.watched_folder_scheduler = :external
  # Watched folders may only read inside these directories (comma-separated). In Docker,
  # host folders are mounted under /watched (see docker-compose.yml).
  config.watched_folder_roots =
    ENV.fetch("WATCHED_FOLDER_ROOTS") { Rails.env.production? ? "/watched" : "" }.split(",").map(&:strip).reject(&:empty?).presence
  # Attached folders are mounted read-only, so imported files stay where they are and are
  # recognized on later scans. Set WATCHED_FOLDER_KEEP_ORIGINALS=false (and mount the folders
  # read-write) for drop folders whose files move into D-cubby.
  config.watched_folder_keep_originals = ENV.fetch("WATCHED_FOLDER_KEEP_ORIGINALS", "true") != "false"

  # Network drops: uploads over WebDAV (the dav service) land in <drop_root>/<folder>/<user>/
  # and are imported as the person who dropped them. See app/services/network_drops.rb.
  # DROP_ROOT is set by docker-compose.yml; development uses tmp/drops. Unset in production
  # (installs from before network drops): drops are off.
  config.drop_root = ENV["DROP_ROOT"].presence || (Rails.root.join("tmp/drops").to_s unless Rails.env.production?)
  config.network_drops_unavailable_reason = ->(_org) { NetworkDrops.unavailable_reason }
  config.dav_url_for = ->(folder) { NetworkDrops.dav_url(folder) }
  # Uploads in pieces (POST /uploads): pieces wait in the storage volume, which the api and
  # worker containers share, and leave the same free space as network drops.
  config.upload_root = ENV.fetch("ASSET_UPLOADS_PATH") { Rails.root.join("storage/asset_uploads").to_s }
  config.upload_reserve_bytes = -> { NetworkDrops.reserve_bytes }
  # With S3 storage, browsers upload straight to the bucket when its CORS rule allows it.
  config.upload_to_bucket = -> { BucketUploads.enabled? }
  config.upload_bucket_endpoint = ENV["S3_PUBLIC_ENDPOINT"].presence

  # AI auto-tagging is configured in .env: DAM_AI_PROVIDER (openai, anthropic or
  # openai_compatible), DAM_AI_MODEL, DAM_AI_API_KEY, DAM_AI_BASE_URL.
end
