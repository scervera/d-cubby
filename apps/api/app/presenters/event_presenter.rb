# Event JSON. Who sent a submission is included only for owners and admins.
module EventPresenter
  PREVIEW_URL_TTL = 1.hour

  module_function

  # For guests, before they sign up too.
  def public(event)
    { name: event.name, description: event.description, organization: event.organization.name, status: event.status,
      closes_at: event.closes_at, terms: event.current_terms&.slice(:version, :body),
      # How a code can be sent, so the form asks for a contact that works.
      channels: { sms: Sms.enabled?, email: Integrations.smtp_enabled? },
      max_file_size: event.max_file_size, max_files: event.max_files_per_guest,
      accepted_types: EventSubmission.accepted_types }
  end

  def summary(event, pending_count: event.submissions.pending.count)
    event.slice(:id, :name, :description, :closes_at, :published_at, :closed_at, :created_at)
         .merge(status: event.status, pending_count: pending_count)
  end

  def detail(event, user)
    detail = summary(event).merge(counts: event.submissions.group(:status).count)
    return detail unless user.admin?

    detail.merge(event.slice(:max_file_size_mb, :max_files_per_guest))
          .merge(url: event.url, terms: event.terms, guests_count: event.guests.count,
                 problems: event.open? ? [] : Events::Readiness.problems(event))
  end

  def guest(guest)
    guest.slice(:id, :name, :email, :mobile, :confirmed_channel, :removed_at, :created_at)
         .merge(email_confirmed: guest.confirmed_channel == "email", mobile_confirmed: guest.confirmed_channel == "sms",
                contact_erased: guest.contact_erased?)
  end

  def submission(submission, user)
    json = submission.slice(:id, :event_id, :filename, :byte_size, :content_type, :status, :asset_id, :created_at, :reviewed_at, :purge_after)
    json[:reviewed_by] = submission.reviewed_by&.name
    # Once approved, the file and its picture are the asset's, which may be in the recycle bin.
    json[:asset_deleted] = submission.approved? && (submission.asset.nil? || submission.asset.deleted_at.present?)
    json[:preview_url] = submission.approved? ? asset_thumbnail(submission) : file_url(submission.preview)
    json[:file_url] = file_url(submission.file)
    json[:submitter] = guest(submission.guest) if user.admin?
    json
  end

  def asset_thumbnail(submission)
    Dam::AssetUrls.thumbnail_url(submission.asset) if submission.asset && submission.asset.deleted_at.nil?
  end

  # What the guest's own device sees.
  def own_submission(submission)
    submission.slice(:id, :client_id, :filename, :byte_size, :error)
              .merge(status: own_status(submission), received_bytes: submission.uploading? ? submission.upload.received_bytes : submission.byte_size)
  end

  # Guests aren't told whether a submission was approved.
  def own_status(submission) = submission.status.in?(EventSubmission::REVIEWABLE) ? "sent" : submission.status

  # Unlike asset URLs, these stop working: nothing here has been approved.
  def file_url(attachment)
    return unless attachment.attached?

    Rails.application.routes.url_helpers.rails_service_blob_proxy_url(
      attachment.blob.signed_id(expires_in: PREVIEW_URL_TTL), attachment.filename,
      host: ENV["ACTIVE_STORAGE_HOST"].presence || "http://localhost:4080"
    )
  end
end
