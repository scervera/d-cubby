require "rails_helper"

RSpec.describe "config/storage.yml" do
  # R2 and B2 refuse a request with both Active Storage's MD5 and the SDK's default CRC.
  it "makes the S3 service send only the checksums a request needs" do
    env = { "S3_BUCKET" => "media", "S3_ACCESS_KEY_ID" => "id", "S3_SECRET_ACCESS_KEY" => "secret",
            "S3_ENDPOINT" => "https://account.r2.cloudflarestorage.com", "S3_REGION" => "auto" }
    configs = with_env(env) { ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/storage.yml")) }
    service = ActiveStorage::Service.configure(:s3, configs.deep_symbolize_keys)
    config = service.client.client.config

    expect(config.request_checksum_calculation).to eq("when_required")
    expect(config.response_checksum_validation).to eq("when_required")
  end

  def with_env(values)
    saved = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    saved.each { |key, value| ENV[key] = value }
  end
end
