require "rails_helper"

# Settings → Organization → Watermark, and "Download with watermark" (the dam gem's
# GET /assets/:id/watermarked, fed by Dam.config.watermark_for).
RSpec.describe "Watermark", type: :request do
  let!(:owner) { create_user(role: "owner") }
  let(:viewer) { create_user(role: "viewer") }
  let(:svg) { %(<svg xmlns="http://www.w3.org/2000/svg" width="20" height="10"><rect width="20" height="10" fill="red"/></svg>) }

  def attach_logo(io: file_fixture("sample.png").open, filename: "logo.png", content_type: "image/png")
    organization.logo.attach(io: io, filename: filename, content_type: content_type)
  end

  def photo_asset
    Dam.current_tenant = organization
    jpeg = (Vips::Image.black(200, 100) + 255).cast(:uchar).copy(interpretation: :srgb).write_to_buffer(".jpg")
    Dam::Asset.new(name: "Beach.jpg", tenant: organization, user: owner).tap do |asset|
      asset.file.attach(io: StringIO.new(jpeg), filename: "Beach.jpg", content_type: "image/jpeg")
      asset.save!
    end
  end

  def update_org(as: owner, **attrs) = patch("/api/v1/organization", params: { organization: attrs }, headers: auth_headers(as), as: :json)

  it "saves the settings (admins only) and reports them" do
    attach_logo

    update_org(as: viewer, watermark_enabled: true)
    expect(response).to have_http_status(:forbidden)

    update_org(watermark_enabled: true, watermark_opacity: 35, watermark_scale: 15, watermark_position: "top_left")
    expect(response).to have_http_status(:ok)
    expect(json.dig("organization", "watermark")).to eq(
      "enabled" => true, "opacity" => 35, "scale" => 15, "position" => "top_left", "logo_usable" => true, "available" => true
    )
  end

  it "rejects settings out of range" do
    update_org(watermark_opacity: 0, watermark_scale: 101, watermark_position: "upper_left")

    expect(response).to have_http_status(:unprocessable_content)
    expect(organization.reload.watermark_opacity).to eq(50)
  end

  it "can't be turned on without a logo the server can draw" do
    update_org(watermark_enabled: true)
    expect(response).to have_http_status(:unprocessable_content)

    attach_logo(io: StringIO.new(svg), filename: "logo.svg", content_type: "image/svg+xml")
    update_org(watermark_enabled: true)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.to_s).to include("PNG, JPEG or WebP")
  end

  it "tells signed-in users whether watermarked downloads are available" do
    get "/api/v1/config", headers: auth_headers(viewer)
    expect(json["watermark_enabled"]).to be(false)

    attach_logo
    organization.update!(watermark_enabled: true)
    get "/api/v1/config", headers: auth_headers(viewer)
    expect(json["watermark_enabled"]).to be(true)

    get "/api/v1/config"
    expect(json).not_to have_key("watermark_enabled")
  end

  it "lets any user download an image with the logo stamped on it, without storing a copy" do
    attach_logo
    organization.update!(watermark_enabled: true, watermark_opacity: 100, watermark_scale: 10, watermark_position: "bottom_right")
    asset = photo_asset

    expect { get "/api/v1/assets/#{asset.id}/watermarked", headers: auth_headers(viewer) }.not_to change(Dam::Asset, :count)

    expect(response).to have_http_status(:ok)
    expect(response.headers["Content-Disposition"]).to include(%(filename="Beach-watermarked.jpg"))
    image = Vips::Image.new_from_buffer(response.body, "")
    expect([ image.width, image.height ]).to eq([ 200, 100 ])
  end

  it "is 404 while the watermark is off" do
    attach_logo
    get "/api/v1/assets/#{photo_asset.id}/watermarked", headers: auth_headers(owner)

    expect(response).to have_http_status(:not_found)
  end
end
