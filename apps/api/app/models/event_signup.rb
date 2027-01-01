# One device signing up for an event: the contact entered, what was agreed to, the code sent
# to the contact, and once that is confirmed, the device's token. Codes and tokens are stored
# only as digests.
class EventSignup < ApplicationRecord
  CHANNELS = %w[sms email].freeze
  TOKEN_PREFIX = "dcubby_guest_".freeze
  CODE_TTL = 10.minutes
  MAX_CODE_ATTEMPTS = 5

  belongs_to :event
  belongs_to :guest, class_name: "EventGuest", optional: true
  belongs_to :terms, class_name: "EventTerms"

  has_secure_token :uid, length: 32
  normalizes :name, with: ->(name) { name.squish }
  normalizes :email, with: ->(email) { email.strip.downcase.presence }
  normalizes :mobile, with: ->(mobile) { Sms.normalize_number(mobile) || mobile.strip.presence }

  validates :name, presence: true, length: { maximum: 120 }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, length: { maximum: 254 }, allow_nil: true
  validates :channel, inclusion: { in: CHANNELS }
  validate :mobile_is_a_number
  validates :terms_accepted_at, presence: { message: "must be accepted" }
  validates :texts_accepted_at, presence: { message: "must be accepted to get a code by text" }, if: -> { channel == "sms" }

  # The confirmed signup a device token belongs to, or nil. Stops working when the event
  # closes or the guest is removed.
  def self.authenticate(token)
    return unless token.to_s.start_with?(TOKEN_PREFIX)

    signup = includes(:guest, :event).find_by(token_digest: Digest::SHA256.hexdigest(token))
    signup if signup&.guest && !signup.guest.removed? && signup.event.open?
  end

  # The mobile number when the server can text it, else the email address.
  def choose_channel
    self.channel = if mobile.present? && Sms.enabled? then "sms"
    elsif email.present? && Integrations.smtp_enabled? then "email"
    end
  end

  def contact = channel == "sms" ? mobile : email

  def confirmed? = confirmed_at.present?

  # Replaces any earlier code. Returns the new one, to send.
  def issue_code!
    code = format("%06d", SecureRandom.random_number(1_000_000))
    update!(code_digest: digest_code(code), code_expires_at: CODE_TTL.from_now, code_attempts: 0)
    code
  end

  # Confirms the contact and returns this device's token, or nil when the code is wrong,
  # expired, used or tried too often.
  def confirm!(code)
    with_lock do
      next if confirmed? || code_digest.nil? || code_expires_at.past? || code_attempts >= MAX_CODE_ATTEMPTS

      unless ActiveSupport::SecurityUtils.secure_compare(code_digest, digest_code(code.to_s.gsub(/\D/, "")))
        increment!(:code_attempts)
        next
      end

      token = TOKEN_PREFIX + SecureRandom.base58(32)
      update!(guest: find_or_create_guest, confirmed_at: Time.current, code_digest: nil, code_expires_at: nil,
              token_digest: Digest::SHA256.hexdigest(token))
      token
    end
  end

  private

  # The same contact is the same guest, whatever name or device it signs up with.
  def find_or_create_guest
    guest = event.guests.create_or_find_by!(confirmed_channel: channel, confirmed_contact: contact) do |new_guest|
      new_guest.assign_attributes(name: name, email: email, mobile: mobile)
    end
    guest.update!(email: guest.email || email, mobile: guest.mobile || mobile)
    guest
  end

  # Keyed, so a copy of the database isn't enough to work out a six-digit code.
  def digest_code(code)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "event-code:#{uid}:#{code}")
  end

  def mobile_is_a_number
    return if mobile.nil?

    if Sms.normalize_number(mobile).nil? then errors.add(:mobile, "isn't a valid number. Include the country code, like +1 555 123 4567.")
    elsif channel == "sms" && !Sms.allowed_number?(mobile) then errors.add(:mobile, "is in a country this server doesn't send texts to")
    end
  end
end
