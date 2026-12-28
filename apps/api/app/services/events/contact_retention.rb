module Events
  # Guests' email addresses and mobile numbers are kept only for a while after their event
  # closes: EVENT_CONTACT_RETENTION_DAYS (30 by default). Then they're erased. Names stay,
  # so owners and admins still see who sent each file.
  module ContactRetention
    ERASED_PREFIX = "erased:".freeze

    module_function

    def days = (ENV["EVENT_CONTACT_RETENTION_DAYS"].presence || 30).to_i

    # Erases what is due; returns how many guests' details were erased.
    def erase_due
      cutoff = days.days.ago
      # Closed by hand or by its closing date, whichever came first.
      ended = Event.where(closed_at: ..cutoff).or(Event.where(closes_at: ..cutoff)).select(:id)
      guests = EventGuest.where(event_id: ended).where.not("confirmed_contact LIKE ?", "#{ERASED_PREFIX}%")
      erased = guests.find_each.count do |guest|
        # The contact identified the guest; a placeholder keeps the row unique without it.
        guest.update_columns(email: nil, mobile: nil, confirmed_contact: "#{ERASED_PREFIX}#{guest.id}", updated_at: Time.current)
      end
      EventSignup.where(event_id: ended).where("email IS NOT NULL OR mobile IS NOT NULL").update_all(email: nil, mobile: nil, updated_at: Time.current)
      Rails.logger.info "Events: erased the contact details of #{erased} guests" if erased.positive?
      erased
    end
  end
end
