# Limits failed WebDAV sign-ins per IP address and per account email. Once a limit is
# reached, even correct passwords are refused until the window ends, so guessing can't
# continue from the same address or against the same account.
class DavAuthThrottle
  LIMITS = {
    ip: { count: 20, within: 5.minutes },
    email: { count: 10, within: 15.minutes }
  }.freeze

  class << self
    # Whether sign-ins from ip, or for email, are blocked right now.
    def blocked?(ip:, email: nil)
      keys(ip, email).any? { |kind, key| NetworkDrops.cache.read(key).to_i >= LIMITS.dig(kind, :count) }
    end

    def record_failure(ip:, email: nil)
      keys(ip, email).each do |kind, key|
        NetworkDrops.cache.increment(key, 1, expires_in: LIMITS.dig(kind, :within)) ||
          NetworkDrops.cache.write(key, 1, expires_in: LIMITS.dig(kind, :within), raw: true)
      end
    end

    private

    def keys(ip, email)
      keys = { ip: "dav_auth:ip:#{ip}" }
      keys[:email] = "dav_auth:email:#{email.to_s.strip.downcase}" if email.present?
      keys
    end
  end
end
