module Events
  # Caps how many codes are sent, so a public invitation link can't run up the text bill or
  # flood someone's phone or inbox.
  class CodeLimits
    PER_CONTACT_HOUR = 5
    PER_CONTACT_DAY = 10
    # Everyone at a venue may share one address, so this only stops bulk abuse.
    PER_IP_HOUR = 100
    PER_EVENT_DAY = 500

    def self.per_server_day = (ENV["EVENT_CODES_PER_DAY"].presence || 1000).to_i

    # Counts a code that is about to be sent; false when a limit is reached.
    def self.claim(event:, contact:, ip:) = new(event, contact, ip).claim

    def initialize(event, contact, ip)
      @event = event
      @contact_digest = EventCodeSend.digest(contact)
      @ip = ip
    end

    def claim
      # One at a time, so requests sent together can't all pass the same count.
      @event.organization.with_lock do
        next false if reached?

        EventCodeSend.create!(event: @event, contact_digest: @contact_digest, ip: @ip)
        true
      end
    end

    private

    def reached?
      hour = EventCodeSend.where(created_at: 1.hour.ago..)
      day = EventCodeSend.where(created_at: 1.day.ago..)

      hour.where(contact_digest: @contact_digest).count >= PER_CONTACT_HOUR ||
        day.where(contact_digest: @contact_digest).count >= PER_CONTACT_DAY ||
        hour.where(ip: @ip).count >= PER_IP_HOUR ||
        day.where(event: @event).count >= PER_EVENT_DAY ||
        day.count >= self.class.per_server_day
    end
  end
end
