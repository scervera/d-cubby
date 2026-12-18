# An occasion that people without an account can send photos and videos to, through an
# invitation link (/e/<token>). Owners and admins manage events; editors also review.
class Event < ApplicationRecord
  MAX_TERMS_LENGTH = 20_000

  belongs_to :organization
  belongs_to :created_by, class_name: "User", optional: true
  has_many :terms_versions, -> { order(:version) }, class_name: "EventTerms", dependent: nil, inverse_of: :event
  has_many :signups, class_name: "EventSignup", dependent: nil, inverse_of: :event
  has_many :guests, class_name: "EventGuest", dependent: nil, inverse_of: :event
  has_many :submissions, class_name: "EventSubmission", dependent: nil, inverse_of: :event

  has_secure_token :token, length: 24
  normalizes :name, with: ->(name) { name.strip }

  validates :name, presence: true, length: { maximum: 120 }
  validates :description, length: { maximum: 2000 }
  validates :closes_at, presence: true
  validates :max_file_size_mb, numericality: { only_integer: true, in: 1..102_400 }
  validates :max_files_per_guest, numericality: { only_integer: true, in: 1..10_000 }
  validate :terms_are_short_enough

  after_save :save_new_terms
  # Rows go through foreign keys (on_delete: cascade), but files need their callbacks.
  before_destroy :keep_if_approved, prepend: true
  before_destroy { submissions.find_each(&:destroy!) }
  before_destroy { EventSignup.where(event_id: id).delete_all }

  def current_terms = terms_versions.last

  def terms = defined?(@new_terms) ? @new_terms : current_terms&.body

  # Saved as a new version when the text changed; guests keep the version they accepted.
  def terms=(body)
    @new_terms = body.to_s.strip
  end

  def status
    if published_at.nil? then "draft"
    elsif closed_at || closes_at.past? then "closed"
    else "open"
    end
  end

  def open? = status == "open"

  # Opens the event to guests (again, if it was closed). False, with errors, when it can't.
  def publish!
    Events::Readiness.problems(self).each { |problem| errors.add(:base, problem[:message]) }
    return false if errors.any?

    update(published_at: Time.current, closed_at: nil)
  end

  def close! = update!(closed_at: Time.current)

  def url = "#{ENV.fetch('APP_URL', 'http://localhost:4080').chomp('/')}/e/#{token}"

  def max_file_size = [ max_file_size_mb.megabytes, Dam::Asset.max_file_size_limit ].min.to_i

  # The ordinary tag approved assets get: the name in the characters a DAM tag allows, or
  # nil when too little is left.
  def tag_name
    tag = I18n.transliterate(name, replacement: " ").gsub(/[^a-zA-Z0-9\s\-_:]/, " ").squish.first(50).strip
    tag if tag.length >= 2
  end

  private

  def terms_are_short_enough
    errors.add(:terms, "is too long (maximum is #{MAX_TERMS_LENGTH} characters)") if terms.to_s.length > MAX_TERMS_LENGTH
  end

  def save_new_terms
    return unless defined?(@new_terms)

    body = remove_instance_variable(:@new_terms)
    latest = terms_versions.reload.last
    return if body.blank? || body == latest&.body

    terms_versions.create!(version: (latest&.version || 0) + 1, body: body)
  end

  # The submitter of an approved asset is known only through its event.
  def keep_if_approved
    return unless submissions.approved.exists?

    errors.add(:base, "This event has approved submissions, so it can't be deleted. Close it instead.")
    throw :abort
  end
end
