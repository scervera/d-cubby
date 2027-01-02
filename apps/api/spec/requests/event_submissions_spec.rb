require "rails_helper"

RSpec.describe "Event submissions", :events, type: :request do
  let(:event) { create_event }
  let(:headers) { guest_headers(event) }
  let(:admin) { create_user(role: "admin") }
  let(:editor) { create_user(role: "editor") }
  let(:viewer) { create_user(role: "viewer") }

  describe "sending files" do
    it "takes a file in pieces and resumes after an interruption" do
      client_id = SecureRandom.uuid
      announce(headers, size: jpeg.bytesize, client_id: client_id)
      expect(json["submission"]).to include("status" => "uploading", "received_bytes" => 0)
      id = json["submission"]["id"]

      send_chunk(headers, id, jpeg.byteslice(0, 1000))
      expect(json["submission"]["received_bytes"]).to eq(1000)
      send_chunk(headers, id, jpeg.byteslice(0, 1000))
      expect(response).to have_http_status(:conflict)
      expect(json["received_bytes"]).to eq(1000)

      # The page was reloaded: the same file goes on where it stopped.
      announce(headers, size: jpeg.bytesize, client_id: client_id)
      expect(json["submission"]).to include("id" => id, "received_bytes" => 1000)

      expect { send_chunk(headers, id, jpeg.byteslice(1000..), offset: 1000) }.to have_enqueued_job(EventSubmissionJob).once
      expect(json["submission"]["status"]).to eq("processing")
      perform_enqueued_jobs(only: EventSubmissionJob)

      submission = EventSubmission.find(id)
      expect(submission).to have_attributes(status: "pending", content_type: "image/jpeg")
      expect(submission.file.download).to eq(jpeg)
      expect(Vips::Image.new_from_buffer(submission.preview.download, "").width).to eq(1280)
      expect(submission.upload.path).not_to exist
    end

    it "refuses pieces past the announced size" do
      announce(headers, size: 10)
      id = json["submission"]["id"]
      send_chunk(headers, id, "x" * 11)
      expect(response).to have_http_status(:content_too_large)
      expect(EventSubmission.find(id).upload.received_bytes).to eq(0)
    end

    it "goes by what a file contains, not its name" do
      submission = submit_photo(headers, body: "<html><script>alert(1)</script></html>", filename: "party.jpg")
      expect(submission).to have_attributes(status: "failed", error: "not_media")
      expect(submission.file).not_to be_attached
    end

    it "tells the guest to send a file again when it can't be processed" do
      allow(Marcel::MimeType).to receive(:for).and_raise(Errno::EIO)
      # submit_photo runs the job and each of its tries.
      submission = submit_photo(headers)
      expect(submission.reload).to have_attributes(status: "failed", error: "not_processed")
      expect(submission.upload.path).not_to exist
      get "/api/v1/guest/submissions/#{submission.id}", headers: headers
      expect(json["submission"]).to include("status" => "failed", "error" => "not_processed")
    end

    it "gives up on a file stuck in processing" do
      submission = submit_photo(headers)
      submission.update_columns(status: "processing", updated_at: 2.days.ago)
      EventHousekeepingJob.perform_now
      expect(submission.reload).to have_attributes(status: "failed", error: "not_processed")
    end

    it "starts over when a failed file is sent again" do
      failed = submit_photo(headers, body: "not a photo")
      announce(headers, size: jpeg.bytesize, client_id: failed.client_id)
      expect(response).to have_http_status(:created)
      expect(json["submission"]).to include("status" => "uploading", "received_bytes" => 0)
      expect(EventSubmission.exists?(failed.id)).to be(false)
    end

    it "keeps to the event's limits" do
      event.update!(max_files_per_guest: 1, max_file_size_mb: 1)
      announce(headers, size: 2.megabytes)
      expect(json["code"]).to eq("invalid")
      announce(headers, size: 10)
      expect(response).to have_http_status(:created)
      announce(headers, size: 10)
      expect(json["code"]).to eq("too_many_files")
    end

    it "refuses files while the disk is nearly full, and says so" do
      allow(FreeSpace).to receive(:bytes).and_return(12.gigabytes)
      with_env("STORAGE_PROVIDER" => "local") do
        announce(headers, size: 1.gigabyte)
        expect(response).to have_http_status(:created)
        # The file on its way counts, and each file is on the disk twice for a moment.
        announce(headers, size: 1.gigabyte)
        expect(response).to have_http_status(:insufficient_storage)
      end
      expect(json["code"]).to eq("server_full")
      with_env("STORAGE_PROVIDER" => "s3") { announce(headers, size: 1.gigabyte) }
      expect(response).to have_http_status(:created)

      allow(FreeSpace).to receive(:bytes).and_return(nil)
      announce(headers, size: 1.gigabyte)
      expect(response).to have_http_status(:created)
    end

    it "keeps what arrived when the disk fills up during an upload" do
      announce(headers, size: jpeg.bytesize)
      id = json["submission"]["id"]
      allow_any_instance_of(Events::Upload).to receive(:append).and_raise(Errno::ENOSPC)
      send_chunk(headers, id, jpeg)
      expect(response).to have_http_status(:insufficient_storage)
      expect(EventSubmission.find(id)).to be_uploading
    end

    it "keeps guests away from each other's files" do
      submission = submit_photo(headers)
      other = guest_headers(event, email: "ben@example.com")
      get "/api/v1/guest/submissions/#{submission.id}", headers: other
      expect(response).to have_http_status(:not_found)
      send_chunk(other, submission.id, "x")
      expect(response).to have_http_status(:not_found)
    end

    it "makes a preview of a video" do
      skip "needs ffmpeg" unless system("which ffmpeg > /dev/null")
      Dir.mktmpdir do |dir|
        system("ffmpeg -loglevel error -f lavfi -i testsrc=duration=1:size=320x240:rate=10 -pix_fmt yuv420p #{dir}/a.mov", exception: true)
        submission = submit_photo(headers, body: File.binread("#{dir}/a.mov"), filename: "a.mov")
        expect(submission).to have_attributes(status: "pending", content_type: "video/quicktime")
        expect(submission.preview).to be_attached
      end
    end
  end

  describe "reviewing" do
    let!(:submission) { submit_photo(headers) }

    def review(action, user) = post("/api/v1/event_submissions/#{submission.id}/#{action}", headers: auth_headers(user))

    it "keeps files out of the library until they're approved" do
      expect(Dam::Asset.count).to eq(0)
      review(:approve, editor)
      expect(json["submission"]["status"]).to eq("approved")

      asset = Dam::Asset.sole
      expect(asset).to have_attributes(user: editor, name: "IMG_1.jpg", tag_names: [ "Spring Picnic" ])
      expect(asset.file.download).to eq(jpeg)
      perform_enqueued_jobs(only: ActiveStorage::PurgeJob)
      expect(asset.reload.file.download).to eq(jpeg)

      get "/api/v1/events/#{submission.event_id}/submissions?status=approved", headers: auth_headers(editor)
      expect(json["submissions"].sole).to include("asset_id" => asset.id, "asset_deleted" => false, "file_url" => nil)
      asset.update!(deleted_at: Time.current)
      get "/api/v1/events/#{submission.event_id}/submissions?status=approved", headers: auth_headers(editor)
      expect(json["submissions"].sole).to include("asset_deleted" => true, "preview_url" => nil)

      # The record survives, without the file; deleting the asset doesn't delete the record.
      expect(submission.reload.file).not_to be_attached
      asset.destroy!
      expect(submission.reload.asset_id).to be_nil

      review(:reject, editor)
      expect(response).to have_http_status(:conflict)
    end

    it "gives a file the library already has the event's tag, without storing it again" do
      existing = Dam::Asset.new(tenant: organization, user: admin, name: "Original.jpg")
      existing.file.attach(io: StringIO.new(jpeg), filename: "Original.jpg", content_type: "image/jpeg")
      existing.save!
      spare = submission.file.blob

      perform_enqueued_jobs(only: ActiveStorage::PurgeJob) { review(:approve, editor) }
      expect(json["submission"]).to include("status" => "approved", "asset_id" => existing.id)
      expect(Dam::Asset.sole).to have_attributes(name: "Original.jpg", user: admin, tag_names: [ "Spring Picnic" ])
      expect(existing.reload.file.download).to eq(jpeg)
      expect(ActiveStorage::Blob.exists?(spare.id)).to be(false)

      # The guest didn't send the asset that was there.
      get "/api/v1/assets/#{existing.id}/submitter", headers: auth_headers(admin)
      expect(json["submitted_by_guest"]).not_to be(true)
    end

    it "shows the submitter only to owners and admins" do
      secrets = [ "Ada Guest", "ada@example.com" ]
      paths = [ "/api/v1/events/#{event.id}", "/api/v1/events/#{event.id}/submissions", "/api/v1/event_submissions/#{submission.id}" ]
      paths.each do |path|
        get path, headers: auth_headers(editor)
        expect(response).to have_http_status(:ok)
        expect(secrets.select { |secret| response.body.include?(secret) }).to eq([]), path
        get path, headers: auth_headers(viewer)
        expect(response).to have_http_status(:forbidden), path
      end
      get "/api/v1/events/#{event.id}/submissions?guest_id=#{submission.guest_id}", headers: auth_headers(editor)
      expect(response).to have_http_status(:forbidden)

      get paths.second, headers: auth_headers(admin)
      expect(json["submissions"].first["submitter"]).to include("name" => "Ada Guest", "email" => "ada@example.com")

      review(:approve, admin)
      asset = Dam::Asset.sole
      [ editor, viewer ].each do |user|
        get "/api/v1/assets/#{asset.id}/submitter", headers: auth_headers(user)
        expect(json).to eq("submitted_by_guest" => true)
        get "/api/v1/assets/#{asset.id}", headers: auth_headers(user)
        expect(response).to have_http_status(:ok)
        expect(secrets.select { |secret| response.body.include?(secret) }).to eq([])
      end
      get "/api/v1/assets/#{asset.id}/submitter", headers: auth_headers(admin)
      expect(json).to include("submitter" => include("name" => "Ada Guest"), "event" => include("name" => "Spring Picnic"))
    end

    it "counts each guest's files by status, for owners and admins" do
      submission.reject!(admin)
      get "/api/v1/events/#{submission.event_id}/guests", headers: auth_headers(admin)
      expect(json["guests"].sole["counts"]).to eq("rejected" => 1)
    end

    it "restores rejected files, or removes them after the retention days" do
      review(:reject, editor)
      review(:restore, editor)
      expect(json["submission"]["status"]).to eq("pending")
      review(:reject, editor)

      travel(organization.retention_days.days - 1.hour) { EventHousekeepingJob.perform_now }
      expect(EventSubmission.exists?(submission.id)).to be(true)
      travel(organization.retention_days.days + 1.hour) { EventHousekeepingJob.perform_now }
      expect(EventSubmission.exists?(submission.id)).to be(false)
    end

    it "doesn't tell guests what was decided" do
      review(:reject, editor)
      get "/api/v1/guest/submissions", headers: headers
      expect(json["submissions"].sole).to include("status" => "sent")
    end

    it "links to files with addresses that expire" do
      get "/api/v1/event_submissions/#{submission.id}", headers: auth_headers(editor)
      path = URI(json["submission"]["file_url"]).path
      get path
      expect(response).to have_http_status(:ok)
      travel(2.hours) { get path }
      expect(response).to have_http_status(:not_found)
    end
  end

  it "cleans up abandoned uploads, unconfirmed signups and old code counts" do
    announce(headers, size: 100)
    abandoned = EventSubmission.last
    send_chunk(headers, abandoned.id, "x" * 50)
    sign_up(event, email: "late@example.com")

    travel(4.days) { EventHousekeepingJob.perform_now }
    expect(EventSubmission.exists?(abandoned.id)).to be(false)
    expect(abandoned.upload.path).not_to exist
    expect(EventSignup.pluck(:email)).to eq([ "ada@example.com" ])
    expect(EventCodeSend.count).to eq(0)
  end

  it "erases guests' contact details once the event has been closed for the retention days" do
    submit_photo(headers)
    guest = EventGuest.last
    other = create_event(name: "Still Open")
    sign_up(other, email: "bea@example.com")
    confirm(json["signup"], emailed_code)
    event.close!

    travel(29.days) { EventHousekeepingJob.perform_now }
    expect(guest.reload).to have_attributes(email: "ada@example.com", contact_erased?: false)

    travel(31.days) { EventHousekeepingJob.perform_now }
    expect(guest.reload).to have_attributes(name: "Ada Guest", email: nil, mobile: nil, contact_erased?: true)
    expect(EventPresenter.guest(guest)).to include("email" => nil, contact_erased: true, email_confirmed: true)
    expect(EventSignup.where(event: event).pluck(:email, :mobile).flatten.compact).to eq([])
    expect(EventGuest.find_by(event: other).email).to eq("bea@example.com")
    expect(guest.submissions.count).to eq(1)

    # Each day after that changes nothing more.
    expect { travel(32.days) { EventHousekeepingJob.perform_now } }.not_to(change { guest.reload.updated_at })
  end

  it "keeps contact details for the days EVENT_CONTACT_RETENTION_DAYS sets" do
    submit_photo(headers)
    event.update!(closes_at: 1.hour.from_now)
    with_env("EVENT_CONTACT_RETENTION_DAYS" => "5") do
      travel(5.days) { EventHousekeepingJob.perform_now }
      expect(EventGuest.last.contact_erased?).to be(false)
      travel(6.days + 2.hours) { EventHousekeepingJob.perform_now }
      expect(EventGuest.last.contact_erased?).to be(true)
    end
  end
end
