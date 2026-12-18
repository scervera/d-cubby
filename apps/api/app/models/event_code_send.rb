# A code that was sent lately. Counted by Events::CodeLimits; removed after two days.
class EventCodeSend < ApplicationRecord
  belongs_to :event

  def self.digest(contact) = OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "event-contact:#{contact}")
end
