class Custom::Llm::ChatgptPlan::Configuration
  def enabled?
    ENV['CHATGPT_WEB_ENABLED'] == 'true'
  end

  def ready?
    enabled? && ENV['CHATGPT_WEB_APPROVED'] == 'true' && client_id.present? &&
      redirect_uri.present? && valid_authentication? && plan_scopes? &&
      Chatwoot.encryption_configured?
  end

  def plan_scopes?
    %w[openid chatgpt.tokens.use.direct].all? { |scope| scopes.include?(scope) }
  end

  def client_id
    ENV.fetch('CHATGPT_WEB_CLIENT_ID', nil)
  end

  def client_secret
    ENV.fetch('CHATGPT_WEB_CLIENT_SECRET', nil)
  end

  def token_auth_method
    ENV.fetch('CHATGPT_WEB_TOKEN_AUTH_METHOD', 'none')
  end

  def valid_authentication?
    return true if token_auth_method == 'none'

    %w[client_secret_post client_secret_basic].include?(token_auth_method) && client_secret.present?
  end

  def redirect_uri
    ENV.fetch('CHATGPT_WEB_REDIRECT_URI', nil)
  end

  def scopes
    ENV.fetch('CHATGPT_WEB_SCOPES', '').split
  end

  def background_approved?
    ENV['CHATGPT_WEB_BACKGROUND_APPROVED'] == 'true'
  end

  def supports?(model, capability)
    catalog = JSON.parse(ENV.fetch('CHATGPT_WEB_MODEL_CAPABILITIES', '{}'))
    catalog.is_a?(Hash) && Array(catalog[model]).include?(capability)
  rescue JSON::ParserError
    false
  end

  def ensure_ready!
    raise Custom::Llm::ChatgptPlan::Unavailable, 'ChatGPT web integration is not enabled' unless ready?
  end
end
