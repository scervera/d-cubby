module EventHelpers
  TELNYX = { "SMS_PROVIDER" => "telnyx", "SMS_FROM" => "+15550001111", "SMS_API_SECRET" => "telnyx-key",
             "SMS_COUNTRY_CODES" => nil }.freeze
  NO_SMS = { "SMS_PROVIDER" => nil }.freeze
  PUBLIC = { "APP_URL" => "https://dam.example.org", "CADDY_TLS" => nil, "SMTP_HOST" => "smtp.example.org",
             "EVENTS_ENABLED" => "true" }.freeze
  TELNYX_URL = "https://api.telnyx.com/v2/messages".freeze

  def create_event(published: true, **attrs)
    organization.events.create!(name: "Spring Picnic", terms: "Be kind.", closes_at: 1.week.from_now,
                                published_at: (Time.current if published), **attrs)
  end

  def signup_params(**overrides)
    { name: "Ada Guest", email: "ada@example.com", terms_version: 1, accept_terms: true }.merge(overrides)
  end

  def sign_up(event, **params)
    post "/api/v1/guest/events/#{event.token}/signups", params: signup_params(**params), as: :json
  end

  def confirm(uid, code)
    post "/api/v1/guest/signups/#{uid}/confirm", params: { code: code }, as: :json
  end

  def emailed_code = ActionMailer::Base.deliveries.last.body.to_s[/^\d{6}$/]

  # A device that finished signing up; returns its headers.
  def guest_headers(event, **params)
    sign_up(event, **params)
    confirm(json["signup"], emailed_code)
    { "Authorization" => "Bearer #{json['token']}" }
  end

  def announce(headers, size:, filename: "IMG_1.jpg", client_id: SecureRandom.uuid)
    post "/api/v1/guest/submissions", params: { client_id: client_id, filename: filename, byte_size: size }, headers: headers, as: :json
  end

  def send_chunk(headers, id, body, offset: 0)
    put "/api/v1/guest/submissions/#{id}/chunk?offset=#{offset}", params: body,
        headers: headers.merge("CONTENT_TYPE" => "application/octet-stream")
  end

  def jpeg = @jpeg ||= Vips::Image.black(1600, 900, bands: 3).copy(interpretation: :srgb).jpegsave_buffer

  # A submission that waits for review.
  def submit_photo(headers, body: jpeg, filename: "IMG_1.jpg")
    announce(headers, size: body.bytesize, filename: filename)
    id = json["submission"]["id"]
    perform_enqueued_jobs(only: EventSubmissionJob) { send_chunk(headers, id, body) }
    EventSubmission.find(id)
  end
end

RSpec.configure do |config|
  config.include EventHelpers
  config.around(:each, :events) do |example|
    Dir.mktmpdir do |dir|
      with_env(EventHelpers::PUBLIC.merge(EventHelpers::NO_SMS).merge("EVENT_UPLOADS_PATH" => dir)) { example.run }
    end
  end
end
