class Custom::ChatgptConnectionService
  def initialize(membership, client: Custom::Llm::ChatgptPlan::HttpClient.new, configuration: Custom::Llm::ChatgptPlan::Configuration.new)
    @membership = membership
    @client = client
    @configuration = configuration
  end

  def allowed?
    @membership && AccountUser.exists?(@membership.id) && @membership.account.active? &&
      Array(@membership.account.reload.custom_attributes['chatgpt_pilot_user_ids']).include?(@membership.user_id)
  end

  def ensure_allowed!
    @configuration.ensure_ready!
    raise Custom::Llm::ChatgptPlan::Unavailable, 'ChatGPT connection is not available for this user' unless allowed?
  end

  def authorize_operation!(operation)
    participant = [@membership.account_id, @membership.user_id]
    policy = Custom::Llm::ChatgptPlan::Selection.new(enabled: @configuration.enabled?, approved: @configuration.ready?,
                                                     participants: allowed? ? [participant] : [])
    policy.resolve(provider: 'chatgpt', account_id: @membership.account_id, user_id: @membership.user_id, operation: operation,
                   context: { member: AccountUser.exists?(@membership.id), connected: connection.connected? })
  end

  def connection
    @connection ||= Custom::ChatgptConnection.find_or_initialize_by(account_user: @membership)
  end

  def status
    {
      enabled: @configuration.enabled? || connection.provider == 'chatgpt', ready: @configuration.ready?, allowed: allowed? == true,
      connected: connection.connected?, provider: connection.provider, model: connection.model,
      subject: connection.subject, preferences: connection.preferences, operations: Custom::Llm::ChatgptPlan::PERSONAL_OPERATIONS
    }
  end

  def connect(code:, transaction:)
    ensure_allowed!
    tokens = @client.token(grant_type: 'authorization_code', code: code, code_verifier: transaction.fetch(:verifier),
                           redirect_uri: transaction.fetch(:redirect_uri))
    identity = Custom::Llm::ChatgptPlan::Identity.new(client_id: @configuration.client_id, jwks: @client.jwks)
                                                 .verify(id_token: tokens.fetch('id_token'), nonce: transaction.fetch(:nonce))
    validate_tokens!(tokens)
    connection.assign_attributes(subject: identity.fetch(:subject), client_id: @configuration.client_id)
    connection.credentials = JSON.generate(with_expiration(tokens))
    connection.save!
  end

  def models
    @client.models(access_token).map { |model| model.slice('slug', 'display_name') }
  end

  def select(provider:, model: nil, preferences: nil)
    raise ArgumentError, 'Unknown AI provider' unless %w[api chatgpt].include?(provider)

    if provider == 'chatgpt'
      ensure_allowed!
      raise ArgumentError, 'Select an available model' unless models.any? { |item| item['slug'] == model }
    end
    attributes = { provider: provider, model: provider == 'chatgpt' ? model : connection.model }
    attributes[:preferences] = preferences if preferences
    connection.update!(attributes)
  end

  def disconnect
    confirmed = true
    if connection.persisted?
      connection.with_lock do
        refresh = connection.token_set['refresh_token']
        begin
          confirmed = false if refresh.blank? && connection.connected?
          @client.revoke(refresh) if refresh.present?
        rescue Custom::Llm::ChatgptPlan::Unavailable, Custom::Llm::ChatgptPlan::InvalidResponse
          confirmed = false
        ensure
          connection.clear_credentials!
        end
      end
    end
    { revoked: confirmed }
  end

  def ensure_capability!(capability)
    ensure_allowed!
    return if @configuration.supports?(connection.model, capability)

    raise Custom::Llm::ChatgptPlan::Unavailable, 'Model capability has not been enabled'
  end

  def ensure_background!
    authorize_operation!('copilot')
    unless @membership.account.reload.feature_enabled?('captain_integration')
      raise Custom::Llm::ChatgptPlan::Unavailable, 'Copilot is disabled for this account'
    end

    raise Custom::Llm::ChatgptPlan::Unavailable, 'Background processing is not approved' unless @configuration.background_approved?
  end

  def ensure_api_dependencies!
    return if connection.preferences['allow_api_dependencies'] == true

    raise Custom::Llm::ChatgptPlan::Unavailable, 'This operation requires explicit API dependency consent'
  end

  def complete(body)
    ensure_capability!('tools') if body[:tools].present?
    token = access_token
    unless body[:model] == connection.model && @client.models(token).any? { |item| item['slug'] == connection.model }
      raise Custom::Llm::ChatgptPlan::Unavailable, 'Select an available model'
    end

    Custom::Llm::ChatgptPlan::Completion.call(client: @client, token: token, body: body)
  end

  def generate(messages:)
    token = access_token
    model = connection.model
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Select an available model' unless @client.models(token).any? { |item| item['slug'] == model }

    input = messages.map { |message| { role: message[:role].to_s == 'system' ? 'developer' : message[:role].to_s, content: message[:content] } }
    transport = ->(**body, &emit) { @client.stream(token, body, &emit) }
    result = Custom::Llm::ChatgptPlan::Responses.new(transport: transport).generate(model: model, input: input)
    Rails.logger.info("[ChatGPT] provider=chatgpt account_id=#{@membership.account_id} user_id=#{@membership.user_id} status=completed")
    result
  end

  private

  def access_token
    ensure_allowed!
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Connect ChatGPT first' unless connection.persisted?

    token = connection.with_lock { locked_access_token }
    raise token if token.is_a?(Custom::Llm::ChatgptPlan::RemoteError)

    token
  end

  # Commit invalidation before raising, while still serializing credential writes.
  def locked_access_token
    tokens = connection.token_set
    unless connection.client_id == @configuration.client_id && tokens['access_token'].present?
      raise Custom::Llm::ChatgptPlan::Unavailable, 'Reconnect ChatGPT'
    end

    tokens = refresh(tokens) if tokens.fetch('expires_at', 0) <= Time.current.to_i + 30
    tokens.fetch('access_token')
  rescue Custom::Llm::ChatgptPlan::RemoteError => e
    connection.update!(credentials: nil) if e.invalid_session?
    e
  end

  def refresh(tokens)
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Reconnect ChatGPT' if tokens['refresh_token'].blank?
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Token refresh is not available yet' if tokens.fetch('earliest_refresh_at',
                                                                                                      0).to_i > Time.current.to_i

    replacement = @client.token(grant_type: 'refresh_token', refresh_token: tokens.fetch('refresh_token'))
    replacement['scope'] ||= tokens['scope']
    validate_tokens!(replacement)
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid refresh response' if replacement['refresh_token'].blank?

    replacement = with_expiration(replacement)
    connection.update!(credentials: JSON.generate(replacement))
    replacement
  end

  def validate_tokens!(tokens)
    valid = tokens['access_token'].is_a?(String) && tokens['access_token'].present? && tokens['token_type'].to_s.casecmp?('bearer') &&
            tokens['expires_in'].is_a?(Numeric) && tokens['expires_in'].positive? && tokens['scope'].to_s.split.include?('chatgpt.tokens.use.direct')
    raise Custom::Llm::ChatgptPlan::Unavailable, 'ChatGPT plan permission was not granted' unless valid
  end

  def with_expiration(tokens)
    tokens.slice('access_token', 'refresh_token', 'scope',
                 'earliest_refresh_at').merge('expires_at' => Time.current.to_i + tokens.fetch('expires_in'))
  end
end
