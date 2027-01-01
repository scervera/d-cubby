require "rails_helper"
require "aws-sdk-s3"
require "active_storage/service/s3_service"

RSpec.describe BucketUploads do
  let(:s3) do
    ActiveStorage::Service::S3Service.new(bucket: "library", region: "auto", access_key_id: "key", secret_access_key: "secret",
                                          endpoint: "https://account.r2.example.com", force_path_style: true)
  end
  let(:bucket_url) { %r{\Ahttps://account\.r2\.example\.com/library/d-cubby-check/} }
  let(:origin) { "https://dam.example.org" }
  let(:s3_env) { { "STORAGE_PROVIDER" => "s3", "APP_URL" => "https://dam.example.org/", "S3_ENDPOINT" => s3.client.client.config.endpoint.to_s } }

  around { |example| with_env(s3_env) { example.run } }

  before do
    allow(ActiveStorage::Blob).to receive(:service).and_return(s3)
    allow(s3).to receive(:delete)
  end

  def bucket_answers(preflight: { "Access-Control-Allow-Origin" => origin }, put: { "Access-Control-Allow-Origin" => origin, "Access-Control-Expose-Headers" => "ETag" })
    stub_request(:options, bucket_url).with(headers: { "Origin" => origin, "Access-Control-Request-Method" => "PUT" })
                                      .to_return(status: 200, headers: preflight)
    stub_request(:put, bucket_url).with(headers: { "Origin" => origin }).to_return(status: 200, headers: put.merge("ETag" => '"abc"'))
  end

  it "passes when the bucket lets this site PUT and read the ETag, and removes its test object" do
    bucket_answers
    expect(described_class.check.to_h).to eq(ok: true, reason: nil)
    expect(s3).to have_received(:delete).with(%r{\Ad-cubby-check/cors-})
  end

  it "explains a missing CORS rule, or one that hides the ETag" do
    bucket_answers(preflight: {})
    expect(described_class.check.reason).to eq("The bucket's CORS rule doesn't allow https://dam.example.org (PUT, HTTP 200).")

    WebMock.reset!
    bucket_answers(put: { "Access-Control-Allow-Origin" => "*" })
    expect(described_class.check.reason).to eq("The bucket's CORS rule doesn't expose the ETag header.")
  end

  it "needs S3 storage, and an https bucket address for an https site" do
    with_env("STORAGE_PROVIDER" => "local") { expect(described_class.check.reason).to match(/this server's disk/) }
    with_env("S3_ENDPOINT" => "http://minio:9000") do
      expect(described_class.check.reason).to match(/Set S3_PUBLIC_ENDPOINT/)
      with_env("S3_PUBLIC_ENDPOINT" => "https://files.example.org") { expect(described_class.unavailable_reason).to be_nil }
    end
    with_env("S3_DIRECT_UPLOADS" => "false") { expect(described_class).not_to be_enabled }
  end

  it "remembers the answer for a while" do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    bucket_answers
    expect(described_class).to be_enabled
    WebMock.reset!
    expect(described_class).to be_enabled
    described_class.forget
    bucket_answers(preflight: {})
    expect(described_class).not_to be_enabled
  end

  it "gives the rule to add, for this site" do
    expect(JSON.parse(described_class.cors_rule)).to eq([ { "AllowedOrigins" => [ origin ], "AllowedMethods" => [ "PUT" ],
                                                            "AllowedHeaders" => [ "*" ], "ExposeHeaders" => [ "ETag" ],
                                                            "MaxAgeSeconds" => 3600 } ])
  end

  it "turns on the dam gem's bucket uploads" do
    allow(described_class).to receive(:enabled?).and_return(true)
    expect(Dam.config.upload_to_bucket.call).to be(true)
  end
end
