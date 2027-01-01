# The submitter record: who sent an event's photos. Only owners and admins may see it.
class EventGuest < ApplicationRecord
  belongs_to :event
  has_many :signups, class_name: "EventSignup", foreign_key: :guest_id, dependent: nil, inverse_of: :guest
  has_many :submissions, class_name: "EventSubmission", foreign_key: :guest_id, dependent: nil, inverse_of: :guest

  scope :active, -> { where(removed_at: nil) }

  def removed? = removed_at.present?

  # Erased some time after the event closed (Events::ContactRetention).
  def contact_erased? = confirmed_contact.start_with?(Events::ContactRetention::ERASED_PREFIX)

  # Signs out all of their devices; the same contact can't sign up for this event again.
  def remove! = update!(removed_at: Time.current)
  def allow! = update!(removed_at: nil)
end
