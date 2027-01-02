require "rails_helper"

# The dam gem tests merging in full; this is what D-cubby adds: roles, guests' files and desktop sync.
RSpec.describe "Duplicates in the library", type: :request do
  let(:owner) { create_user(role: "owner") }

  def add_asset(name, user: owner, body: "same")
    Dam::Asset.new(name: name, tenant: organization, user: user).tap do |asset|
      asset.file.attach(io: StringIO.new(body), filename: name, content_type: "text/plain")
      asset.save!
    end
  end

  def merge(user = owner)
    get "/api/v1/duplicates", headers: auth_headers(user)
    post "/api/v1/duplicates/merge", params: { key: json["groups"].sole["key"] }, headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  it "shows them to owners and admins, and merges them into the oldest" do
    kept = add_asset("first.txt")
    copy = add_asset("second.txt", user: create_user(role: "editor"))
    organization.update!(retention_days: 12)

    %w[editor viewer].each do |role|
      user = create_user(role: role)
      get "/api/v1/duplicates", headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)
      post "/api/v1/duplicates/merge", params: { all: true }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:forbidden)
    end
    expect(copy.reload.deleted_at).to be_nil

    admin = create_user(role: "admin")
    get "/api/v1/duplicates", headers: auth_headers(admin)
    expect(json).to include("retention_days" => 12, "totals" => include("groups" => 1, "copies" => 1, "bytes" => 4))
    expect(json["groups"].sole).to include("keep_id" => kept.id, "blocked" => nil)

    merge(admin)
    expect(copy.reload.deleted_at).to be_present
    expect(kept.reload.deleted_at).to be_nil
  end

  it "moves guests' files to the asset that is kept, without naming the guest as its sender", :events do
    kept = add_asset("first.txt")
    copy = add_asset("second.txt")
    event = create_event
    guest = event.guests.create!(name: "Ada Guest", email: "ada@example.com", confirmed_channel: "email", confirmed_contact: "ada@example.com")
    submission = event.submissions.create!(guest: guest, asset: copy, client_id: "1", filename: "second.txt", byte_size: 4, status: "approved")

    merge
    expect(submission.reload).to have_attributes(asset_id: kept.id, duplicate: true)
    get "/api/v1/assets/#{kept.id}/submitter", headers: auth_headers(owner)
    expect(json["submitted_by_guest"]).not_to be(true)
  end

  it "keeps the file downloaded on the devices that kept a copy", if: Gem.loaded_specs.key?("dam-sync") do
    kept = add_asset("first.txt")
    copy = add_asset("second.txt")
    only_copy, both = %w[Studio Laptop].map { |name| DamSync::Device.create!(user: owner, name: name) }
    DamSync::Pin.create!(device: only_copy, asset: copy)
    [ kept, copy ].each { |asset| DamSync::Pin.create!(device: both, asset: asset) }

    merge
    expect(DamSync::Pin.where(asset_id: kept.id).pluck(:device_id)).to contain_exactly(only_copy.id, both.id)
  end
end
