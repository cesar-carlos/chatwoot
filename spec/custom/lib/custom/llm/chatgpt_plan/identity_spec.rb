require 'spec_helper'
require 'openssl'

module Custom; end
module Custom::Llm; end
require_relative '../../../../../../custom/lib/custom/llm/chatgpt_plan'
require_relative '../../../../../../custom/lib/custom/llm/chatgpt_plan/identity'

RSpec.describe Custom::Llm::ChatgptPlan::Identity do
  let(:key) { OpenSSL::PKey::RSA.generate(2048) }
  let(:jwk) { JWT::JWK.new(key) }
  let(:verifier) { described_class.new(client_id: 'oaiapp_test', jwks: { keys: [jwk.export] }) }
  let(:claims) do
    { 'iss' => 'https://auth.openai.com', 'aud' => 'oaiapp_test', 'sub' => 'person',
      'exp' => Time.now.to_i + 600, 'iat' => Time.now.to_i, 'nonce' => 'transaction-nonce' }
  end

  def verify(payload)
    token = JWT.encode(payload, key, 'RS256', kid: jwk.kid)
    verifier.verify(id_token: token, nonce: 'transaction-nonce')
  end

  it 'returns only verified identity metadata' do
    expect(verify(claims)).to eq(issuer: claims['iss'], subject: 'person', client_id: 'oaiapp_test')
  end

  [{ 'iss' => 'https://attacker.test' }, { 'aud' => 'another-client' }, { 'nonce' => 'another-attempt' },
   { 'sub' => '' }, { 'exp' => 1 }, { 'azp' => 'another-client' }].each do |override|
    it "rejects invalid #{override.keys.first}" do
      expect { verify(claims.merge(override)) }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
    end
  end

  it 'rejects an unsigned token' do
    token = JWT.encode(claims, nil, 'none')
    expect { verifier.verify(id_token: token, nonce: 'transaction-nonce') }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end

  it 'rejects a missing expiration' do
    expect { verify(claims.except('exp')) }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end
end
