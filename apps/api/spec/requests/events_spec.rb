require "rails_helper"

RSpec.describe "Managing events", :events, type: :request do
  let(:admin) { create_user(role: "admin") }
  let(:editor) { create_user(role: "editor") }
  let(:viewer) { create_user(role: "viewer") }
  let(:attributes) { { name: "Spring Picnic", terms: "Be kind.", closes_at: 1.week.from_now } }

  def create_draft(attrs = attributes)
    post "/api/v1/events", params: { event: attrs }, headers: auth_headers(admin), as: :json
    json["event"]
  end

  it "lets an admin create, publish, close and reopen one" do
    event = create_draft
    expect(response).to have_http_status(:created)
    expect(event).to include("status" => "draft", "problems" => [])
    expect(event["url"]).to match(%r{\Ahttps://dam\.example\.org/e/\w{24}\z})

    post "/api/v1/events/#{event['id']}/publish", headers: auth_headers(admin)
    expect(json["event"]["status"]).to eq("open")
    post "/api/v1/events/#{event['id']}/close", headers: auth_headers(admin)
    expect(json["event"]["status"]).to eq("closed")
    post "/api/v1/events/#{event['id']}/publish", headers: auth_headers(admin)
    expect(json["event"]["status"]).to eq("open")
  end

  it "needs a closing date" do
    create_draft(attributes.except(:closes_at))
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "says why an event can't be published" do
    event = create_draft(attributes.merge(terms: ""))
    with_env("SMTP_HOST" => nil, "APP_URL" => "http://dcubby.local") do
      get "/api/v1/events/#{event['id']}", headers: auth_headers(admin)
      expect(json["event"]["problems"].map { |p| p["code"] }).to eq(%w[terms no_codes not_public])

      post "/api/v1/events/#{event['id']}/publish", headers: auth_headers(admin)
      expect(response).to have_http_status(:unprocessable_content)
      expect(Event.last.status).to eq("draft")
    end
  end

  it "keeps each version of the terms" do
    event = create_event
    event.update!(name: "Renamed", terms: "Be kind.")
    event.update!(terms: "Be very kind.")
    expect(event.terms_versions.pluck(:version, :body)).to eq([ [ 1, "Be kind." ], [ 2, "Be very kind." ] ])
  end

  it "gives editors a view without links, terms or guests, and viewers nothing" do
    event = create_event
    get "/api/v1/events/#{event.id}", headers: auth_headers(editor)
    expect(response).to have_http_status(:ok)
    expect(json["event"].keys).not_to include("url", "guests_count", "terms")

    [ [ :post, "/publish" ], [ :post, "/close" ], [ :delete, "" ], [ :get, "/guests" ] ].each do |verb, path|
      send(verb, "/api/v1/events/#{event.id}#{path}", headers: auth_headers(editor))
      expect(response).to have_http_status(:forbidden), "#{verb} #{path}"
    end

    get "/api/v1/events", headers: auth_headers(viewer)
    expect(response).to have_http_status(:forbidden)
  end

  it "deletes an event with its guests and files, unless something was approved" do
    event = create_event
    submission = submit_photo(guest_headers(event))
    other = create_event
    submit_photo(guest_headers(other)).approve!(admin)

    delete "/api/v1/events/#{event.id}", headers: auth_headers(admin)
    expect(response).to have_http_status(:no_content)
    expect(EventSubmission.exists?(submission.id)).to be(false)

    delete "/api/v1/events/#{other.id}", headers: auth_headers(admin)
    expect(response).to have_http_status(:unprocessable_content)
    expect(Event.exists?(other.id)).to be(true)
  end

  describe "invitations" do
    def invite(event, emails, user: admin)
      perform_enqueued_jobs do
        post "/api/v1/events/#{event.id}/invitations", params: { emails: emails }, headers: auth_headers(user), as: :json
      end
    end

    let(:mails) { ActionMailer::Base.deliveries }

    before { mails.clear }

    it "emails each person the link and its QR code" do
      event = create_event(name: "Ada & Bob", description: "Bring <b>cake</b>")
      invite(event, [ "Ann@example.com ", "bob@example.com", "ann@example.com" ])
      expect(json).to eq("sent" => 2)
      expect(mails.map(&:to)).to eq([ [ "ann@example.com" ], [ "bob@example.com" ] ])

      mail = mails.first
      expect(mail.text_part.decoded).to include(event.url)
      html = mail.html_part.decoded
      expect(html).to include(event.url, "Ada &amp; Bob", "cid:#{mail.attachments.first.cid}")
      expect(html).not_to include("<b>cake")
      expect(mail.attachments.first.decoded).to start_with("\x89PNG".b)
    end

    it "writes in the organization's language" do
      event = create_event
      event.organization.update!(default_locale: "it")
      invite(event, [ "ann@example.com" ])
      expect(mails.last.subject).to eq(I18n.t("event_mailer.invitation.subject", event: event.name, locale: :it)).and(not_start_with("Share"))
      expect(mails.last.html_part.decoded).to include(I18n.t("event_mailer.invitation.button", locale: :it))
    end

    it "keeps the addresses out of the log" do
      log = StringIO.new
      logger = ActiveJob::Base.logger
      ActiveJob::Base.logger = ActiveSupport::Logger.new(log)
      invite(create_event, [ "ann@example.com" ])
      expect(log.string).to include("EventMailer")
      expect(log.string).not_to include("ann@example.com")
    ensure
      ActiveJob::Base.logger = logger
    end

    it "sends nothing when an address is wrong, the event isn't open, or email isn't set up" do
      event = create_event
      invite(event, [ "ann@example.com", "nonsense" ])
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to include("nonsense")
      invite(event, Array.new(101) { |i| "p#{i}@example.com" })
      expect(response).to have_http_status(:unprocessable_content)
      invite(create_event(published: false), [ "ann@example.com" ])
      expect(response).to have_http_status(:unprocessable_content)
      with_env("SMTP_HOST" => nil) { invite(event, [ "ann@example.com" ]) }
      expect(response).to have_http_status(:unprocessable_content)
      invite(event, [ "ann@example.com" ], user: editor)
      expect(response).to have_http_status(:forbidden)
      expect(mails).to be_empty
    end

    it "gives anyone with the link its QR code, once the event is published" do
      event = create_event
      get "/api/v1/guest/events/#{event.token}/qr"
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("image/png")
      expect(Vips::Image.new_from_buffer(response.body, "").width).to be > 600

      get "/api/v1/guest/events/#{create_event(published: false).token}/qr"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe Events::Readiness do
    it "tells public addresses from local ones" do
      public_urls = %w[https://dam.example.org https://8.8.8.8 https://dam.example.org:8443]
      local_urls = [ "http://dam.example.org", "https://dcubby.local", "https://10.0.0.5", "https://192.168.1.2", "https://127.0.0.1",
                     "https://localhost", "https://[fd00::1]", "https://nas", "", nil, "https://bad host" ]
      expect(public_urls.reject { |url| described_class.public_address?(url) }).to eq([])
      expect(local_urls.select { |url| described_class.public_address?(url) }).to eq([])
      with_env("CADDY_TLS" => "internal") { expect(described_class.public_address?("https://dam.example.org")).to be(false) }
    end
  end
end
