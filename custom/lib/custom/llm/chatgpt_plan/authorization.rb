require 'securerandom'
require 'digest'
require 'base64'
require 'uri'

# The store must provide write(key, value, expires_in:) and atomic take(key).
# Only registered web clients may use this boundary; no dynamic local client.
class Custom::Llm::ChatgptPlan::Authorization
  TTL = 600
  ENDPOINT = 'https://auth.openai.com/api/accounts/authorize'.freeze

  def initialize(client_id:, redirect_uri:, scopes:, store:)
    validate_callback!(redirect_uri)
    raise ArgumentError, 'A registered web client is required' if client_id.to_s.empty? || client_id == 'dynamic_agent_client'
    raise ArgumentError, 'Identity scope is required' unless scopes.is_a?(Array) && scopes.include?('openid')

    @client_id = client_id
    @redirect_uri = redirect_uri
    @scopes = scopes
    @store = store
  end

  def start(binding:)
    state = SecureRandom.urlsafe_base64(32)
    transaction = {
      verifier: SecureRandom.urlsafe_base64(64), nonce: SecureRandom.urlsafe_base64(32),
      binding: binding, client_id: @client_id, redirect_uri: @redirect_uri
    }
    @store.write(key(state), transaction, expires_in: TTL)
    query = URI.encode_www_form(
      client_id: @client_id, redirect_uri: @redirect_uri, response_type: 'code', scope: @scopes.join(' '),
      resource: 'https://api.openai.com/v1',
      state: state, nonce: transaction[:nonce], code_challenge_method: 'S256',
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(transaction[:verifier]), padding: false)
    )
    "#{ENDPOINT}?#{query}"
  end

  def consume(state:, binding:)
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid authorization state' unless state.is_a?(String) && state.match?(/\A[A-Za-z0-9_-]{43}\z/)

    transaction = @store.take(key(state))
    valid = transaction && transaction[:binding] == binding && transaction[:client_id] == @client_id &&
            transaction[:redirect_uri] == @redirect_uri
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Expired or invalid authorization transaction' unless valid

    transaction
  end

  private

  def validate_callback!(redirect_uri)
    uri = URI.parse(redirect_uri)
    valid = uri.is_a?(URI::HTTPS) && uri.host && !uri.userinfo && !uri.fragment && !uri.query
    raise ArgumentError, 'A registered HTTPS callback is required' unless valid
  end

  def key(state)
    "chatgpt_oauth:#{Digest::SHA256.hexdigest(state)}"
  end
end
