require "rails_helper"
require "anthropic" # the providers load their SDKs only when used

RSpec.describe Integrations::AiCheck do
  def with_openai(&)
    with_env("DAM_AI_PROVIDER" => "openai", "DAM_AI_API_KEY" => "sk-test", "DAM_AI_MODEL" => "gpt-4o", &)
  end

  def stub_openai(status:, body:)
    stub_request(:post, "https://api.openai.com/v1/chat/completions")
      .to_return(status: status, headers: { "content-type" => "application/json" }, body: body.to_json)
  end

  it "shows the provider's own reason and a hint when it refuses the key" do
    stub_openai(status: 401, body: { error: { message: "You have insufficient permissions for this operation. Missing scopes: model.request." } })
    result = with_openai { described_class.new.call }

    expect(result.ok).to be(false)
    expect(result.message).to include("OpenAI refused the request (HTTP 401): You have insufficient permissions for this operation. Missing scopes: model.request.")
    expect(result.message).to include("a restricted key needs permission to make model requests")
  end

  it "points at the IP allowlist when the provider refuses the server's address" do
    stub_openai(status: 401, body: { error: { message: "Your IP is not authorized to make this request." } })
    result = with_openai { described_class.new.call }

    expect(result.message).to include("(HTTP 401): Your IP is not authorized to make this request.")
    expect(result.message).to include("add it to the IP allowlist")
    expect(result.message).not_to include("Check the API key")
  end

  it "points at the model name when the model isn't found" do
    stub_openai(status: 404, body: { error: { message: "The model `gpt-9` does not exist" } })
    result = with_openai { described_class.new.call }

    expect(result.message).to include("(HTTP 404): The model `gpt-9` does not exist.")
    expect(result.message).to include("check the model name")
  end

  it "explains an Anthropic refusal from the SDK's error" do
    error = Anthropic::Errors::AuthenticationError.new(url: URI("https://api.anthropic.com/v1/messages"), status: 401, headers: {}, request: nil, response: nil,
                                                       body: { "type" => "error", "error" => { "type" => "authentication_error", "message" => "invalid x-api-key" } })
    provider = instance_double(Dam::Ai::Providers::Anthropic)
    allow(provider).to receive(:analyze_image).and_raise(error)
    allow(Dam::Ai::Providers).to receive(:current).and_return(provider)
    result = with_env("DAM_AI_PROVIDER" => "anthropic", "DAM_AI_API_KEY" => "k") { described_class.new.call }

    expect(result.message).to start_with("Anthropic refused the request (HTTP 401): invalid x-api-key.")
  end

  it "passes with the tags the model suggests" do
    stub_openai(status: 200, body: { model: "gpt-4o", choices: [ { finish_reason: "stop", message: { content: { existing_tags: [], new_tags: %w[red square] }.to_json } } ] })
    result = with_openai { described_class.new.call }

    expect(result.ok).to be(true)
    expect(result.message).to include("suggested: red, square")
  end
end
