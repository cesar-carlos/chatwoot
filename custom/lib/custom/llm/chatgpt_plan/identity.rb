require 'jwt'

# JWKS must come from the issuer's fixed discovery endpoint, never token headers.
class Custom::Llm::ChatgptPlan::Identity
  ISSUER = 'https://auth.openai.com'.freeze

  def initialize(client_id:, jwks:)
    @client_id = client_id
    @jwks = jwks
  end

  def verify(id_token:, nonce:)
    claims, = JWT.decode(id_token, nil, true, algorithms: ['RS256'], jwks: @jwks,
                                              iss: ISSUER, verify_iss: true, aud: @client_id, verify_aud: true,
                                              verify_expiration: true, verify_not_before: true, verify_iat: true,
                                              required_claims: %w[iss aud sub exp iat nonce])
    validate_binding!(claims, nonce)
    validate_party!(claims)

    { issuer: claims['iss'], subject: claims['sub'], client_id: @client_id }
  rescue JWT::DecodeError
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid ChatGPT identity'
  end

  private

  def validate_party!(claims)
    if claims['aud'].is_a?(Array) && claims['aud'].size > 1 && claims['azp'] != @client_id
      raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid authorized party'
    end
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid authorized party' if claims['azp'] && claims['azp'] != @client_id
  end

  def validate_binding!(claims, nonce)
    valid = nonce.is_a?(String) && !nonce.empty? && claims['nonce'] == nonce &&
            claims['sub'].is_a?(String) && !claims['sub'].empty?
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid ChatGPT identity' unless valid
  end
end
