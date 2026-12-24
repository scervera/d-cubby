require "open3"

# Network drops: people upload into watched folders from Finder, Windows Explorer or
# Cyberduck over WebDAV (the dav service, docker/dav). The dam gem decides who may drop and
# imports the files; this module holds the server's side of the setup.
module NetworkDrops
  # The cache for sign-in failure counts and for coalescing notifications (Solid Cache in
  # production). Tests swap in a memory store: NetworkDrops.cache = ActiveSupport::Cache::MemoryStore.new
  class << self
    attr_writer :cache

    def cache = @cache || Rails.cache
  end

  module_function

  # Where uploads are written (<root>/<folder id>/<user id>/), or nil when the server has
  # no drop volume. Set in config/initializers/dam.rb.
  def root = Dam.config.drop_root

  # Why drops can't be turned on, or nil. WebDAV sends the app password with every request,
  # so it is only offered over HTTPS (development excepted, for trying it on localhost).
  def unavailable_reason
    return if Rails.env.development? || app_url.start_with?("https://")

    "Network drops need HTTPS, because apps send your password with every request. " \
      "Run dcubby reconfigure and choose a domain name or LAN HTTPS."
  end

  # The largest file a drop can take, in MB, when something on the way limits it: Cloudflare
  # refuses requests over 100 MB, and Finder and Windows Explorer send each file whole. Behind
  # the proxy a DNS-only drop address avoids it; through a tunnel there is none. nil: no limit
  # but D-cubby's own.
  CLOUDFLARE_LIMIT_MB = 100

  def max_file_mb
    CLOUDFLARE_LIMIT_MB if CloudflareTunnel.enabled? || (CloudflareOrigin.enabled? && CloudflareOrigin.drop_address.nil?)
  end

  # Behind Cloudflare, drop folders use their own DNS-only address when there is one, since
  # the proxy refuses files over 100 MB.
  def dav_url(folder) = "#{dav_base_url}/dav/#{folder.dav_slug}/"

  # Lists every folder the user may drop into.
  def dav_root_url = "#{dav_base_url}/dav/"

  def dav_base_url
    drop = CloudflareOrigin.drop_address
    drop ? "https://#{drop}" : app_url
  end

  def app_url = ENV["APP_URL"].to_s.chomp("/")

  # Bytes free for drops, or nil when it can't be read. `df -Pk` works with GNU and BusyBox,
  # and no shell is involved.
  def free_bytes(path = root)
    out, status = Open3.capture2("df", "-Pk", path.to_s, err: File::NULL)
    return unless status.success?

    available_kb = out.lines.last.to_s.split[3]
    Integer(available_kb, exception: false)&.*(1024)
  rescue SystemCallError
    nil
  end

  # Space left free on the drop volume: an upload that would go below it gets 507.
  def reserve_bytes = ENV.fetch("DROP_MIN_FREE_GB", "2").to_f.gigabytes
end
