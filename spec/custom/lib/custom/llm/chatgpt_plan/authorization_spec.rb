require 'spec_helper'

module Custom; end
module Custom::Llm; end
require_relative '../../../../../../custom/lib/custom/llm/chatgpt_plan'
require_relative '../../../../../../custom/lib/custom/llm/chatgpt_plan/authorization'

require_relative '../../../../../../custom/lib/custom/llm/chatgpt_plan/transaction_store'

RSpec.describe Custom::Llm::ChatgptPlan::Authorization do
  let(:records) { {} }
  let(:store) { instance_double(Custom::Llm::ChatgptPlan::TransactionStore) }
  let(:binding) { { account_id: 1, user_id: 2, session_id: 'server-session' } }
  let(:options) do
    { client_id: 'oaiapp_test', redirect_uri: 'https://example.test/oauth/callback', scopes: %w[openid profile], store: store }
  end
  let(:authorization) { described_class.new(**options) }

  before do
    allow(store).to receive(:write) do |key, value, expires_in:|
      raise ArgumentError unless expires_in == 600

      records[key] = value
    end
    allow(store).to receive(:take) { |key| records.delete(key) }
  end

  def start
    URI.decode_www_form(URI.parse(authorization.start(binding: binding)).query).to_h
  end

  it 'uses PKCE and never exposes the verifier or session binding in the authorization URL' do
    params = start
    transaction = authorization.consume(state: params.fetch('state'), binding: binding)
    challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(transaction[:verifier]), padding: false)
    expect(params).to include('code_challenge' => challenge, 'code_challenge_method' => 'S256', 'nonce' => transaction[:nonce])
    expect(params.values).not_to include(transaction[:verifier], 'server-session')
  end

  it 'consumes a transaction once' do
    params = start
    authorization.consume(state: params['state'], binding: binding)
    expect { authorization.consume(state: params['state'], binding: binding) }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end

  %i[account_id user_id session_id].each do |field|
    it "rejects a callback from another #{field}" do
      params = start
      expect do
        authorization.consume(state: params['state'], binding: binding.merge(field => 'different'))
      end.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
    end
  end

  it 'rejects an expired transaction' do
    params = start
    records.clear
    expect { authorization.consume(state: params['state'], binding: binding) }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end

  it 'creates independent state and PKCE values for simultaneous attempts' do
    first = start
    second = start
    %w[state nonce code_challenge].each { |field| expect(first[field]).not_to eq(second[field]) }
  end

  it 'rejects the local dynamic client' do
    expect { described_class.new(**options, client_id: 'dynamic_agent_client') }.to raise_error(ArgumentError)
  end

  %w[http://example.test/callback https://user:password@example.test/callback https://example.test/callback#fragment].each do |uri|
    it "rejects unsafe callback #{uri}" do
      expect { described_class.new(**options, redirect_uri: uri) }.to raise_error(ArgumentError)
    end
  end
end
