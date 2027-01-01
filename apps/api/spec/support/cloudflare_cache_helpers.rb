# Stubs GET /api/v1/cache_probe/... (CloudflareCache) on any host. By default Cloudflare
# passes it on (a new value each time, cf-cache-status DYNAMIC); cached: true answers the
# same value with HIT, as a zone rule that keeps copies would.
module CloudflareCacheHelpers
  def stub_cache_probe(cached: false)
    count = 0
    stub_request(:get, %r{/api/v1/cache_probe/}).to_return do
      count += 1
      { status: 200, headers: { "cf-ray" => "8f1-IAD", "cf-cache-status" => cached && count.even? ? "HIT" : "DYNAMIC" },
        body: %({"probe":"#{cached ? 'same' : SecureRandom.hex(4)}"}) }
    end
  end
end

RSpec.configure do |config|
  config.include CloudflareCacheHelpers
  # Checks of a site behind Cloudflare also ask the probe; a spec can stub it again.
  config.before { stub_cache_probe if defined?(WebMock) }
end
