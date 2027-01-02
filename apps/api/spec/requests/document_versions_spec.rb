require "rails_helper"

# The dam gem tests versions in full; this is how they work with D-cubby's users and roles.
RSpec.describe "Document versions", type: :request do
  let(:owner) { create_user(role: "owner") }
  let(:editor) { create_user(role: "editor") }
  let(:viewer) { create_user(role: "viewer") }
  let(:document) do
    Dam::Asset.new(name: "notes.txt", tenant: organization, user: owner).tap do |asset|
      asset.file.attach(io: StringIO.new("first"), filename: "notes.txt", content_type: "text/plain")
      asset.save!
    end
  end

  def check_in(user, body, filename: "notes.txt")
    post "/api/v1/uploads", params: { upload: { filename: filename, byte_size: body.bytesize, check_in_asset_id: document.id, note: "Edited" } },
                            headers: auth_headers(user), as: :json
    return unless response.created?

    id = json["id"]
    put "/api/v1/uploads/#{id}/piece?offset=0", params: body, headers: auth_headers(user).merge("CONTENT_TYPE" => "application/octet-stream")
    perform_enqueued_jobs(only: Dam::AssetUploadJob) { post "/api/v1/uploads/#{id}/finish", headers: auth_headers(user) }
    get "/api/v1/uploads/#{id}", headers: auth_headers(user)
  end

  around { |example| with_env("S3_DIRECT_UPLOADS" => "false") { example.run } }

  it "lets an editor check out and check in someone else's document, and shows who did" do
    post "/api/v1/assets/#{document.id}/check_out", headers: auth_headers(editor)
    expect(json["checked_out_by"]).to include("id" => editor.id, "name" => editor.name)
    delete "/api/v1/assets/#{document.id}", headers: auth_headers(owner)
    expect(response).to have_http_status(:conflict)

    check_in(editor, "second")
    expect(json).to include("status" => "done", "version" => 2)

    get "/api/v1/assets/#{document.id}/versions", headers: auth_headers(viewer)
    expect(json["versions"].map { |version| [ version["number"], version["user"]["name"], version["note"] ] })
      .to eq([ [ 2, editor.name, "Edited" ], [ 1, owner.name, nil ] ])
  end

  it "warns when the filename isn't the document's" do
    check_in(editor, "second", filename: "notes-final.txt")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to include("code" => "filename_mismatch", "expected_filename" => "notes.txt")
  end

  it "is for editors and above" do
    post "/api/v1/assets/#{document.id}/check_out", headers: auth_headers(viewer)
    expect(response).to have_http_status(:forbidden)
  end
end
