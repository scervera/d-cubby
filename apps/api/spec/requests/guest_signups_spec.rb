require "rails_helper"

RSpec.describe "Guests signing up for an event", :events, type: :request do
  let(:event) { create_event }

  it "shows the invitation without signing in, but not a draft's" do
    get "/api/v1/guest/events/#{event.token}"
    expect(json["event"]).to include("name" => "Spring Picnic", "status" => "open", "terms" => { "version" => 1, "body" => "Be kind." },
                                     "channels" => { "sms" => false, "email" => true })
    get "/api/v1/guest/events/#{create_event(published: false).token}"
    expect(response).to have_http_status(:not_found)
  end

  it "confirms an email address with a code, once" do
    sign_up(event)
    expect(response).to have_http_status(:created)
    expect(json).to include("channel" => "email", "sent_to" => "ada@example.com")
    uid = json["signup"]
    code = emailed_code
    expect(EventSignup.last.attributes.values.map(&:to_s)).not_to include(code)

    confirm(uid, code)
    expect(json).to include("token" => start_with("dcubby_guest_"), "name" => "Ada Guest")
    expect(EventGuest.last).to have_attributes(confirmed_channel: "email", confirmed_contact: "ada@example.com", mobile: nil)

    confirm(uid, code)
    expect(json["code"]).to eq("wrong_code")
  end

  it "texts the mobile number when both are given, and leaves the email unconfirmed" do
    texts = []
    stub_request(:post, EventHelpers::TELNYX_URL).to_return { |request| texts << JSON.parse(request.body); { status: 200, body: "{}" } }
    with_env(EventHelpers::TELNYX) do
      sign_up(event, mobile: "(555) 123-4567", accept_texts: true)
      expect(json).to include("channel" => "sms", "sent_to" => "+15551234567")
      confirm(json["signup"], texts.last["text"][/\A\d{6}/])
    end

    expect(response).to have_http_status(:ok)
    expect(EventPresenter.guest(EventGuest.last)).to include("email" => "ada@example.com", "mobile" => "+15551234567",
                                                             email_confirmed: false, mobile_confirmed: true)
  end

  it "sends the code in the language of the guest's page, else the organization's" do
    texts = []
    stub_request(:post, EventHelpers::TELNYX_URL).to_return { |request| texts << JSON.parse(request.body); { status: 200, body: "{}" } }
    with_env(EventHelpers::TELNYX) { sign_up(event, mobile: "+1 555 123 4567", accept_texts: true, locale: "es") }
    code = texts.last["text"][/\A\d{6}/]
    expect(texts.last["text"]).to eq(I18n.t("events.code_text", code: code, event: "Spring Picnic", locale: :es))
    expect(texts.last["text"]).not_to include("is your code")

    sign_up(event, email: "fr@example.com", locale: "fr")
    expect(ActionMailer::Base.deliveries.last.subject).to eq(I18n.t("event_mailer.code.subject", event: "Spring Picnic", locale: :fr))

    event.organization.update!(default_locale: "de")
    sign_up(event, email: "de@example.com", locale: "xx")
    mail = ActionMailer::Base.deliveries.last
    expect(mail.subject).to eq(I18n.t("event_mailer.code.subject", event: "Spring Picnic", locale: :de)).and(not_start_with("Your code"))
    expect(mail.body.to_s).to include(I18n.t("event_mailer.code.expires", locale: :de))
  end

  it "uses the email address when the server can't send texts, keeping the number" do
    sign_up(event, mobile: "+1 555 123 4567")
    expect(json["channel"]).to eq("email")
    expect(EventSignup.last.mobile).to eq("+15551234567")
  end

  it "refuses sign-ups that miss something" do
    sign_up(event, email: "")
    expect(json["code"]).to eq("contact_needed")
    sign_up(event, accept_terms: false)
    expect(json["details"]).to have_key("terms_accepted_at")
    sign_up(event, terms_version: 0)
    expect(json["code"]).to eq("terms_changed")
    sign_up(event, name: " ")
    expect(json["details"]).to have_key("name")

    with_env(EventHelpers::TELNYX) do
      sign_up(event, mobile: "+15551234567")
      expect(json["details"]).to have_key("texts_accepted_at")
      sign_up(event, mobile: "+881612345678", accept_texts: true)
      expect(json["details"]).to have_key("mobile")
      sign_up(event, mobile: "12", accept_texts: true)
      expect(json["details"]).to have_key("mobile")
    end
    expect(EventSignup.count).to eq(0)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "stops accepting a code after five wrong tries, or ten minutes" do
    sign_up(event)
    uid, code = json["signup"], emailed_code
    wrong = code == "000000" ? "111111" : "000000"
    5.times { confirm(uid, wrong) }
    confirm(uid, code)
    expect(json["code"]).to eq("wrong_code")

    post "/api/v1/guest/signups/#{uid}/code"
    code = emailed_code
    travel(11.minutes) { confirm(uid, code) }
    expect(json["code"]).to eq("wrong_code")
    confirm(uid, code)
    expect(response).to have_http_status(:ok)
  end

  it "limits codes per contact, and per event" do
    5.times { sign_up(event) }
    expect(response).to have_http_status(:created)
    sign_up(event, email: "ADA@example.com")
    expect(response).to have_http_status(:too_many_requests)
    sign_up(event, email: "ben@example.com")
    expect(response).to have_http_status(:created)

    stub_const("Events::CodeLimits::PER_EVENT_DAY", 6)
    sign_up(event, email: "cy@example.com")
    expect(response).to have_http_status(:too_many_requests)
  end

  it "says so when the provider refuses, without logging the number" do
    stub_request(:post, EventHelpers::TELNYX_URL).to_return(status: 400, body: "+15551234567 is bad")
    logged = []
    allow(Rails.logger).to receive(:error) { |message| logged << message }
    with_env(EventHelpers::TELNYX) { sign_up(event, mobile: "+15551234567", accept_texts: true) }

    expect(response).to have_http_status(:bad_gateway)
    expect(json["code"]).to eq("not_sent")
    expect(logged.join).to include("Sms::Error 400").and(satisfy { |text| text.exclude?("5551234567") })
  end

  it "treats the same contact as the same guest, and keeps removed guests out" do
    guest_headers(event)
    headers = guest_headers(event, name: "Someone Else")
    expect(EventGuest.pluck(:name)).to eq([ "Ada Guest" ])

    patch "/api/v1/events/#{event.id}/guests/#{EventGuest.last.id}", params: { removed: true },
          headers: auth_headers(create_user(role: "owner")), as: :json
    get "/api/v1/guest/submissions", headers: headers
    expect(response).to have_http_status(:unauthorized)

    sign_up(event)
    confirm(json["signup"], emailed_code)
    expect(json["code"]).to eq("removed")
  end

  it "signs devices out when the event closes" do
    headers = guest_headers(event)
    event.close!
    get "/api/v1/guest/submissions", headers: headers
    expect(response).to have_http_status(:unauthorized)
    sign_up(event, email: "new@example.com")
    expect(response).to have_http_status(:gone)
  end

  it "gives guests no access to the library, nor users to the guest API" do
    headers = guest_headers(event)
    %w[/api/v1/assets /api/v1/events /api/v1/users /api/v1/tags].each do |path|
      get path, headers: headers
      expect(response).to have_http_status(:unauthorized), path
    end
    get "/api/v1/guest/submissions", headers: auth_headers(create_user)
    expect(response).to have_http_status(:unauthorized)
  end
end
