# A photo or video a guest sent to an event. It is not a DAM asset, so nobody finds it in the
# library, until it is approved.
#
#   uploading -> processing -> pending -> approved
#                   |             ^ |
#                   v             | v
#                 failed        rejected (removed after the retention days)
class EventSubmission < ApplicationRecord
  STATUSES = %w[uploading processing failed pending approved rejected].freeze
  REVIEWABLE = %w[pending approved rejected].freeze

  belongs_to :event
  belongs_to :guest, class_name: "EventGuest"
  belongs_to :asset, class_name: "Dam::Asset", optional: true
  belongs_to :reviewed_by, class_name: "User", optional: true
  has_one_attached :file
  # A JPEG for reviewers, without the photo's metadata.
  has_one_attached :preview

  # Only the last part of a path, without control characters.
  normalizes :filename, with: ->(name) { File.basename(name.to_s.tr("\\", "/")).gsub(/[[:cntrl:]]/, "").strip }

  validates :client_id, presence: true, length: { maximum: 100 }
  validates :filename, presence: true, length: { maximum: 255 }
  validates :byte_size, numericality: { only_integer: true, greater_than: 0 }
  validates :status, inclusion: { in: STATUSES }
  validate :file_is_small_enough, on: :create

  enum :status, STATUSES.index_by(&:itself), default: "uploading"

  scope :purge_due, -> { rejected.where(purge_after: ..Time.current) }

  after_destroy_commit { upload.delete }

  # Photos and videos the DAM accepts.
  # Photos and videos: not the design files that are images too (Photoshop, Pixelmator).
  def self.accepted_types = Dam::Asset.new.accepted_types.grep(%r{\A(image|video)/}) - Dam::DesignFile::TYPES

  def upload = Events::Upload.new(self)

  # Adds it to the library. The reviewer becomes the asset's user: guests have no account,
  # and the submitter is shown only to owners and admins. A file the library already has isn't
  # stored again: its asset gets the event's tag.
  def approve!(reviewer)
    spare_blob = nil
    with_lock do
      return false unless pending?

      new_asset = Dam::Asset.new(tenant: event.organization, user: reviewer, name: filename)
      new_asset.file.attach(file.blob)
      new_asset.tag_names = [ event.tag_name ].compact
      added = Dam::Deduplication.add(new_asset) or raise ActiveRecord::RecordInvalid, new_asset
      update!(status: "approved", asset: added.asset, duplicate: added.duplicate?, reviewed_by: reviewer, reviewed_at: Time.current)
      # A new asset owns the file now: let go of it without deleting it.
      spare_blob = file.blob if added.duplicate?
      file.detach
    end
    spare_blob&.purge_later
    preview.purge_later
    true
  end

  def reject!(reviewer)
    with_lock do
      return false unless pending?

      update!(status: "rejected", reviewed_by: reviewer, reviewed_at: Time.current,
              purge_after: event.organization.retention_days.days.from_now)
    end
    true
  end

  # Back to waiting for review.
  def restore!
    with_lock do
      return false unless rejected?

      update!(status: "pending", reviewed_by: nil, reviewed_at: nil, purge_after: nil)
    end
    true
  end

  private

  def file_is_small_enough
    return if event.nil? || byte_size.to_i <= event.max_file_size

    errors.add(:byte_size, "is over this event's limit of #{ActiveSupport::NumberHelper.number_to_human_size(event.max_file_size)}")
  end
end
