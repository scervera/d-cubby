# A password for one app that can only sign in with an email and password, such as Finder,
# Windows Explorer or Cyberduck connecting to a drop folder over WebDAV. The account
# password is never accepted there: those apps save it in the computer's keychain.
#
# Only a SHA-256 digest is stored. The password is random and long, so a fast digest is
# enough, and it is checked on every WebDAV request.
class AppPassword < ApplicationRecord
  PREFIX = "dcubby_app_".freeze
  # Writes last_used_at at most this often.
  TOUCH_INTERVAL = 1.minute

  belongs_to :user

  # The plain password; only on the instance that created it.
  attr_reader :password

  scope :active, -> { where(revoked_at: nil) }

  normalizes :name, with: ->(name) { name.strip }
  validates :name, presence: true, length: { maximum: 120 }

  before_validation :generate_password, on: :create

  # The active user an email and app password belong to, or nil.
  def self.authenticate(email, password)
    return if email.blank? || !password.to_s.start_with?(PREFIX)

    app_password = active.joins(:user).find_by(token_digest: digest(password), users: { email: email.to_s.strip.downcase })
    return if app_password.nil? || app_password.user.disabled?

    app_password.touch_used
    app_password.user
  end

  def self.digest(password) = Digest::SHA256.hexdigest(password.to_s)

  def revoke! = update!(revoked_at: Time.current)

  def touch_used
    update_column(:last_used_at, Time.current) if last_used_at.nil? || last_used_at < TOUCH_INTERVAL.ago
  end

  private

  def generate_password
    @password = PREFIX + SecureRandom.base58(32)
    self.token_digest = self.class.digest(@password)
  end
end
