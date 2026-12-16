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
