module Integrations
  # Asks the configured AI provider to tag a small bundled sample image.
  class AiCheck
    SAMPLE = Rails.root.join("lib/integrations/sample.png")

    # What usually causes each refusal.
    HINTS = {
      401 => "Check the API key: it must be active, and a restricted key needs permission to make model requests.",
      403 => "The key can't use this model or project (or the project's IP allowlist doesn't include this server).",
      404 => "The model isn't available to this key: check the model name.",
      429 => "The account is over its rate limit, or out of credit."
    }.freeze

    NAMES = { "openai" => "OpenAI", "anthropic" => "Anthropic", "openai_compatible" => "The AI server" }.freeze

    def call
      return Result.new(ok: false, message: "AI auto-tagging is not configured") unless Dam.ai_tagging_enabled?

      provider = Dam::Ai::Providers.current
      result = provider.analyze_image(
        prompt: "Suggest up to three short tags for this image. Return JSON with existing_tags (empty) and new_tags.",
        image_bytes: File.binread(SAMPLE), mime: "image/png",
        schema: Dam::Ai::AutoTaggingService::TAG_SCHEMA, max_tokens: 256
      )
      tags = Array(result.data["new_tags"]).first(3)
      Result.new(ok: true, message: "#{provider.name} (#{result.model}) suggested: #{tags.join(', ').presence || 'no tags'}")
    rescue StandardError => e
      status = http_status(e)
      raise unless status

      name = ENV["DAM_AI_PROVIDER"].to_s
      Result.new(ok: false, message: refusal(NAMES.fetch(name, name), status, provider_message(e)))
    end

    private

    def refusal(name, status, detail)
      [ "#{name} refused the request (HTTP #{status})#{": #{detail.chomp('.')}" if detail}.", HINTS[status] ].compact.join(" ")
    end

    # Faraday errors (OpenAI and compatible servers) carry a response hash; the Anthropic
    # SDK's carry status and body.
    def http_status(error)
      if error.respond_to?(:response) && error.response.is_a?(Hash)
        error.response[:status]
      elsif error.respond_to?(:status) && error.status.is_a?(Integer)
        error.status
      end
    end

    # The provider's own explanation, from {"error": {"message": ...}} or {"message": ...}.
    def provider_message(error)
      body = error.response[:body] if error.respond_to?(:response) && error.response.is_a?(Hash)
      body ||= error.body if error.respond_to?(:body)
      body = JSON.parse(body) if body.is_a?(String)
      return unless body.is_a?(Hash)

      detail = body["error"].is_a?(Hash) ? body["error"]["message"] : body["message"]
      detail.to_s.squish.truncate(300).presence
    rescue JSON::ParserError
      nil
    end
  end
end
