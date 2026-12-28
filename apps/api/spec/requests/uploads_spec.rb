require "rails_helper"

# Uploads in pieces come from the dam gem (Dam::AssetUpload, POST /uploads), which tests them in
# detail. These check how D-cubby wires them up: sign-in, organizations, where pieces wait,
# the free space kept, and cleanup. They also run with files in an S3 bucket
# (spec/support/s3_storage.rb), where pieces still wait on this server's disk.
RSpec.describe "Uploads in pieces", type: :request do
  let(:editor) { create_user(role: "editor") }
  let(:headers) { auth_headers(editor) }

  around do |example|
    Dir.mktmpdir do |dir|
      root = Dam.config.upload_root
      Dam.config.upload_root = dir
      # Through this server unless an example sends files straight to the bucket: with S3
      # storage that is the path dam 0.12.1 broke (POST /uploads answered 500).
      with_env("S3_DIRECT_UPLOADS" => example.metadata[:to_bucket] ? nil : "false") { example.run }
    ensure
      Dam.config.upload_root = root
    end
  end

  def announce(**attrs)
    post "/api/v1/uploads", params: { upload: { filename: "Beach.jpg", byte_size: jpeg.bytesize, content_type: "image/jpeg" }.merge(attrs) },
                            headers: headers, as: :json
  end

  it "adds a file sent in pieces to the sender's organization" do
    announce(client_id: "beach-1", tag_names: [ "Summer" ])
    expect(response).to have_http_status(:created), response.body
    expect(json["destination"]).to eq("server")
    id = json["id"]
    expect(Dam::AssetUpload.find(id).pieces.path.to_s).to start_with(Dam.config.upload_root)

    put "/api/v1/uploads/#{id}/piece?offset=0", params: jpeg, headers: headers.merge("CONTENT_TYPE" => "application/octet-stream")
    expect(json["received_bytes"]).to eq(jpeg.bytesize)
    perform_enqueued_jobs(only: Dam::AssetUploadJob) { post "/api/v1/uploads/#{id}/finish", headers: headers }

    get "/api/v1/uploads/#{id}", headers: headers
    expect(json["status"]).to eq("done")
    asset = Dam::Asset.find(json["asset_id"])
    expect(asset).to have_attributes(user: editor, tenant: organization)
    expect(asset.tag_names).to eq([ "Summer" ])
    expect(asset.file.download).to eq(jpeg)
  end

  it "keeps the same free space as network drops" do
    allow(Dam::AssetUpload).to receive(:free_bytes).and_return(NetworkDrops.reserve_bytes + jpeg.bytesize - 1)
    announce
    expect(response).to have_http_status(:insufficient_storage)
    expect(json["code"]).to eq("no_space")
  end

  # On disk the finished file is briefly there twice; in a bucket only the pieces use this disk.
  it "needs room for the file twice on disk, and once with S3 storage" do
    allow(Dam::AssetUpload).to receive(:free_bytes).and_return(NetworkDrops.reserve_bytes + jpeg.bytesize)
    announce
    expect(response).to have_http_status(S3Storage.enabled? ? :created : :insufficient_storage)
  end

  it "removes a deleted user's uploads with their pieces, and runs the daily cleanup" do
    announce
    upload = Dam::AssetUpload.find(json["id"])
    upload.pieces.append(StringIO.new(jpeg.byteslice(0, 100)), offset: 0)

    editor.destroy!
    expect(Dam::AssetUpload.exists?(upload.id)).to be(false)
    expect(upload.pieces.path).not_to exist

    recurring = YAML.load(ERB.new(Rails.root.join("config/recurring.yml").read).result, aliases: true)
    schedule = recurring.dig("production", "asset_upload_housekeeping")
    expect(schedule["class"].constantize).to eq(Dam::AssetUploadHousekeepingJob)
  end

  it "adds a file sent straight to the S3 bucket", :s3_storage, :to_bucket do
    # The bucket's CORS rule matters to browsers only (BucketUploads checks it); this sends
    # the parts from Ruby.
    allow(BucketUploads).to receive(:enabled?).and_return(true)
    announce(client_id: "beach-2")
    expect(response).to have_http_status(:created), response.body
    expect(json).to include("destination" => "bucket", "parts" => [])
    expect(json["piece_size"]).to be >= jpeg.bytesize
    id = json["id"]

    post "/api/v1/uploads/#{id}/part_url", params: { part_number: 1 }, headers: headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    url = URI(json["url"])
    answer = Net::HTTP.start(url.host, url.port, use_ssl: url.scheme == "https") { |http| http.send_request("PUT", url.request_uri, jpeg) }
    expect(answer).to be_a(Net::HTTPSuccess), answer.body
    etag = answer["ETag"]

    perform_enqueued_jobs(only: Dam::AssetUploadJob) do
      post "/api/v1/uploads/#{id}/finish", params: { parts: [ { part_number: 1, etag: etag } ] }, headers: headers, as: :json
    end
    get "/api/v1/uploads/#{id}", headers: headers
    expect(json["status"]).to eq("done"), json.inspect
    asset = Dam::Asset.find(json["asset_id"])
    expect(asset).to have_attributes(user: editor, tenant: organization)
    expect(asset.file.download).to eq(jpeg)
  end
end
