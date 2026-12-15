require "rails_helper"

# Workspaces set up before setup asked for the public-beta acknowledgment: they see the
# notice until an admin acknowledges it, and are never locked out without it.
RSpec.describe "Public beta acknowledgment for existing workspaces", type: :request do
  let!(:owner) { create_user(role: "owner") }
  let(:admin) { create_user(role: "admin") }
  let(:editor) { create_user(role: "editor") }

  def acknowledge(user)
    patch "/api/v1/organization", params: { organization: { acknowledge_beta: true } }, headers: auth_headers(user), as: :json
  end

  it "starts unacknowledged, and says so to signed-in users" do
    expect(organization).not_to be_beta_acknowledged

    get "/api/v1/config", headers: auth_headers(editor)
    expect(json["beta_acknowledged"]).to be(false)

    get "/api/v1/organization", headers: auth_headers(editor)
    expect(json.dig("organization", "beta")).to include("acknowledged" => false, "acknowledged_at" => nil)
  end

  it "doesn't block uploads, browsing or downloads while unacknowledged" do
    post "/api/v1/assets", params: { asset: { name: "sample.png", file: fixture_file_upload("sample.png", "image/png") } },
                           headers: auth_headers(editor)
    expect(response).to have_http_status(:created), response.body

    get "/api/v1/assets", headers: auth_headers(editor)
    expect(response).to have_http_status(:ok)

    get "/api/v1/assets/#{Dam::Asset.sole.id}/stream", headers: auth_headers(editor)
    expect(response.status).to be_between(200, 399)
  end

  it "lets an owner or admin acknowledge it once, for the whole workspace" do
    freeze_time do
      acknowledge(admin)
      expect(response).to have_http_status(:ok)
      expect(json.dig("organization", "beta")).to include("acknowledged" => true, "acknowledged_by" => admin.name)
    end

    first = organization.reload.beta_acknowledged_at
    travel 1.day do
      acknowledge(owner)
      expect(organization.reload).to have_attributes(beta_acknowledged_at: first, beta_acknowledged_by: admin)
    end

    get "/api/v1/config", headers: auth_headers(editor)
    expect(json["beta_acknowledged"]).to be(true)
  end

  it "doesn't let editors acknowledge for the workspace" do
    acknowledge(editor)

    expect(response).to have_http_status(:forbidden)
    expect(organization.reload).not_to be_beta_acknowledged
  end

  it "leaves the acknowledgment alone on other organization updates" do
    patch "/api/v1/organization", params: { organization: { name: "Acme Studio", acknowledge_beta: false } },
                                  headers: auth_headers(owner), as: :json

    expect(response).to have_http_status(:ok)
    expect(organization.reload).to have_attributes(name: "Acme Studio", beta_acknowledged?: false)
  end

  it "keeps the record when the acknowledging user is deleted" do
    acknowledge(admin)
    admin.app_passwords.delete_all
    User.where(id: admin.id).delete_all

    expect(organization.reload).to have_attributes(beta_acknowledged?: true, beta_acknowledged_by_id: nil)
  end
end
