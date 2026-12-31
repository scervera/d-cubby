require "rails_helper"

# ApiCacheMiddleware: no shared cache may keep an API answer (see the initializer).
RSpec.describe "API cache headers", type: :request do
  it "makes signed-in answers private and no-store, for caches in between too" do
    user = create_user(role: "owner")
    get "/api/v1/users/me", headers: auth_headers(user)
    expect(response).to have_http_status(:ok)
    expect(response.headers["cache-control"]).to eq("private, no-store")
    expect(response.headers["cdn-cache-control"]).to eq("no-store")
    expect(response.headers["cloudflare-cdn-cache-control"]).to eq("no-store")
  end

  it "covers answers without a login, errors, and the dam engine's routes" do
    get "/api/v1/setup"
    expect(response.headers["cache-control"]).to eq("private, no-store")
    get "/api/v1/uploads/1"
    expect(response).to have_http_status(:unauthorized)
    expect(response.headers["cache-control"]).to eq("private, no-store")
    expect(response.headers["cdn-cache-control"]).to eq("no-store")
  end

  it "leaves the rest of the site alone" do
    get "/health"
    expect(response.headers["cdn-cache-control"]).to be_nil
  end

  it "answers the probe with a new value each time, never to be kept" do
    get "/api/v1/cache_probe/abc/uploads/1"
    first = response.parsed_body["probe"]
    get "/api/v1/cache_probe/abc/uploads/1"
    expect(response.parsed_body["probe"]).to match(/\A\h{32}\z/).and(satisfy { |value| value != first })
    expect(response.headers["cache-control"]).to eq("private, no-store")
    expect(response.headers["cloudflare-cdn-cache-control"]).to eq("no-store")
  end
end
