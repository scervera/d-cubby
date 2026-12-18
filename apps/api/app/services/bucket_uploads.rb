require "net/http"

# Whether browsers upload straight into the S3 bucket (the dam gem's "bucket" destination)
# instead of through this server. That needs S3 storage, a bucket address browsers can use
# from this site, and a CORS rule on the bucket that lets this site PUT and read the ETag.
# The CORS rule is tested by uploading a small object the way a browser would; the answer is
# remembered for a while, so a rule added later is picked up without a restart.
#
#   S3_PUBLIC_ENDPOINT   the bucket's address for browsers, when it differs from S3_ENDPOINT
#   S3_DIRECT_UPLOADS    "false" keeps every upload going through this server
module BucketUploads
  Result = Struct.new(:ok, :reason, keyword_init: true)

  CACHE_KEY = "bucket_uploads/check".freeze

  module_function

  def enabled?
    return false unless possible?

    Rails.cache.fetch(CACHE_KEY, expires_in: 10.minutes) { check.ok }
  end

  # Settings alone allow it (before testing the bucket).
  def possible? = unavailable_reason.nil?

  def unavailable_reason
    return "Files are stored on this server's disk." unless ENV["STORAGE_PROVIDER"] == "s3"
    return "Turned off (S3_DIRECT_UPLOADS=false)." if ENV["S3_DIRECT_UPLOADS"] == "false"
    if site_origin.blank?
      "APP_URL isn't set."
    elsif site_origin.start_with?("https:") && !browser_endpoint.start_with?("https:")
      "Browsers can't send files from an https site to the bucket at #{browser_endpoint}. Set S3_PUBLIC_ENDPOINT to an https address for it."
    end
  end

  # Uploads a small object to a signed link with this site as the Origin, as a browser would,
  # and checks the bucket's CORS answer. Removes the object again.
  def check
    reason = unavailable_reason
    return Result.new(ok: false, reason: reason) if reason

    service = ActiveStorage::Blob.service
    key = "d-cubby-check/cors-#{SecureRandom.hex(8)}"
    url = URI(Aws::S3::Presigner.new(client: browser_client(service)).presigned_url(:put_object, bucket: service.bucket.name, key: key,
                                                                                               expires_in: 300))
    preflight = request(Net::HTTP::Options.new(url), "Access-Control-Request-Method" => "PUT",
                                                     "Access-Control-Request-Headers" => "content-type")
    return Result.new(ok: false, reason: cors_reason(preflight, "PUT")) unless allowed?(preflight)

    put = Net::HTTP::Put.new(url)
    put.body = "d-cubby CORS check"
    answer = request(put, "Content-Type" => "text/plain")
    service.delete(key)
    return Result.new(ok: false, reason: "The bucket refused the test upload (HTTP #{answer.code}).") unless answer.is_a?(Net::HTTPSuccess)
    return Result.new(ok: false, reason: cors_reason(answer, "reading the upload's answer")) unless allowed?(answer)
    unless exposed?(answer, "etag")
      return Result.new(ok: false, reason: "The bucket's CORS rule doesn't expose the ETag header.")
    end

    Result.new(ok: true, reason: nil)
  rescue StandardError => e
    Result.new(ok: false, reason: "The bucket couldn't be reached at #{browser_endpoint}: #{e.message}")
  end

  # The rule to add to the bucket, in the JSON most providers take (AWS, R2, B2, Wasabi).
  def cors_rule
    JSON.pretty_generate([ { AllowedOrigins: [ site_origin ], AllowedMethods: [ "PUT" ], AllowedHeaders: [ "*" ],
                             ExposeHeaders: [ "ETag" ], MaxAgeSeconds: 3600 } ])
  end

  def forget = Rails.cache.delete(CACHE_KEY)

  def site_origin
    uri = URI(ENV["APP_URL"].to_s)
    "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}" if uri.host
  rescue URI::InvalidURIError
    nil
  end

  def browser_endpoint
    ENV["S3_PUBLIC_ENDPOINT"].presence || ENV["S3_ENDPOINT"].presence || "https://s3.#{ENV.fetch('S3_REGION', 'us-east-1')}.amazonaws.com"
  end

  def browser_client(service)
    endpoint = ENV["S3_PUBLIC_ENDPOINT"].presence
    client = service.client.client
    return client unless endpoint

    Aws::S3::Client.new(region: client.config.region, credentials: client.config.credentials, endpoint: endpoint,
                        force_path_style: client.config.force_path_style)
  end

  def request(request, headers)
    request["Origin"] = site_origin
    headers.each { |name, value| request[name] = value }
    url = request.uri
    Net::HTTP.start(url.host, url.port, use_ssl: url.scheme == "https", open_timeout: 5, read_timeout: 15) { |http| http.request(request) }
  end

  def allowed?(response)
    response["Access-Control-Allow-Origin"].to_s.strip.in?([ "*", site_origin ])
  end

  def exposed?(response, header)
    names = response["Access-Control-Expose-Headers"].to_s.downcase.split(",").map(&:strip)
    names.include?(header) || names.include?("*")
  end

  def cors_reason(response, what)
    "The bucket's CORS rule doesn't allow #{site_origin} (#{what}, HTTP #{response.code})."
  end
end
