require "rails_helper"

RSpec.describe "Watched folder choices", type: :request do
  let!(:owner) { create_user(role: "owner") }
  let(:editor) { create_user(role: "editor") }
  let(:root) { Dir.mktmpdir }

  before { allow(Dam.config).to receive(:watched_folder_roots).and_return([ root ]) }
  after { FileUtils.rm_rf(root) }

  def choices(user = owner)
    get "/api/v1/watched_folder_choices", headers: auth_headers(user)
    expect(response).to have_http_status(:ok), response.body
    json
  end

  it "lists attached folders and their subfolders, in order, three levels deep" do
    FileUtils.mkdir_p(%w[inbox/photos/2026/jan inbox/clients photos].map { |d| File.join(root, d) })

    expect(choices["roots"]).to eq([ root ])
    expect(choices["folders"].map { |f| [ f["path"].delete_prefix(root), f["depth"] ] }).to eq([
      [ "/inbox", 1 ], [ "/inbox/clients", 2 ], [ "/inbox/photos", 2 ], [ "/inbox/photos/2026", 3 ], [ "/photos", 1 ]
    ])
    expect(choices["truncated"]).to be(false)
  end

  it "leaves out files, hidden folders and symlinks, which could lead outside the roots" do
    outside = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(root, "inbox/.cache"))
    File.write(File.join(root, "notes.txt"), "x")
    File.symlink(outside, File.join(root, "escape"))

    expect(choices["folders"].map { |f| f["path"] }).to eq([ File.join(root, "inbox") ])
  ensure
    FileUtils.rm_rf(outside) if outside
  end

  it "marks folders that are already watched" do
    FileUtils.mkdir_p(File.join(root, "inbox"))
    FileUtils.mkdir_p(File.join(root, "photos"))
    post "/api/v1/watched_folders", headers: auth_headers(owner),
                                    params: { watched_folder: { name: "Inbox", path: File.join(root, "inbox"), scan_frequency_value: 5,
                                                                scan_frequency_unit: "minutes", max_file_size_bytes: 1.gigabyte } }
    expect(response).to have_http_status(:created), response.body

    expect(choices["folders"].to_h { |f| [ File.basename(f["path"]), f["in_use"] ] }).to eq("inbox" => true, "photos" => false)
  end

  it "stops at a limit and says so" do
    stub_const("Api::V1::WatchedFolderChoicesController::MAX_FOLDERS", 2)
    FileUtils.mkdir_p(%w[a b c].map { |d| File.join(root, d) })

    expect(choices["folders"].size).to eq(2)
    expect(choices["truncated"]).to be(true)
  end

  it "lists nothing without roots, and nothing for a missing root" do
    allow(Dam.config).to receive(:watched_folder_roots).and_return(nil)
    expect(choices).to include("roots" => [], "folders" => [])

    allow(Dam.config).to receive(:watched_folder_roots).and_return([ File.join(root, "missing") ])
    expect(choices["folders"]).to eq([])
  end

  it "is only for admins" do
    get "/api/v1/watched_folder_choices", headers: auth_headers(editor)
    expect(response).to have_http_status(:forbidden)
  end
end
