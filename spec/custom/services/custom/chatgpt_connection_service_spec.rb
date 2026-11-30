require 'rails_helper'

RSpec.describe Custom::ChatgptConnectionService do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:membership) { account.account_users.find_by!(user_id: user.id) }
  let(:client) { instance_double(Custom::Llm::ChatgptPlan::HttpClient) }
  let(:config) { instance_double(Custom::Llm::ChatgptPlan::Configuration, ensure_ready!: nil, client_id: 'oaiapp_test') }
  let(:service) { described_class.new(membership, client: client, configuration: config) }
  let(:tokens) do
    { 'access_token' => 'private-access', 'refresh_token' => 'private-refresh', 'scope' => 'chatgpt.tokens.use.direct',
      'expires_at' => 1.hour.from_now.to_i }
  end

  before do
    account.update!(custom_attributes: { 'chatgpt_pilot_user_ids' => [user.id] })
    service.connection.update!(client_id: 'oaiapp_test', subject: 'person', credentials: tokens.to_json, model: 'test-model')
  end

  it 'encrypts stored credentials' do
    raw = ActiveRecord::Base.connection.select_value("SELECT credentials FROM chatgpt_connections WHERE id = #{service.connection.id}")
    expect(raw).not_to include('private-access', 'private-refresh')
  end

  it 'uses only account-visible models when saving the preference' do
    allow(client).to receive(:models).with('private-access').and_return([{ 'slug' => 'test-model', 'display_name' => 'Test' }])
    service.select(provider: 'chatgpt', model: 'test-model')
    expect(service.connection.reload.provider).to eq('chatgpt')
    expect { service.select(provider: 'chatgpt', model: 'unavailable') }.to raise_error(ArgumentError)
  end

  it 'rechecks membership and pilot eligibility before inference' do
    account.update!(custom_attributes: {})
    expect(client).not_to receive(:stream)
    expect { service.generate(messages: []) }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end

  it 'rotates a refresh token once and persists its replacement' do
    service.connection.update!(credentials: tokens.merge('expires_at' => 0).to_json)
    allow(client).to receive(:token).with(grant_type: 'refresh_token', refresh_token: 'private-refresh').and_return(
      'access_token' => 'new-access', 'refresh_token' => 'new-refresh', 'token_type' => 'Bearer', 'expires_in' => 3600
    )
    allow(client).to receive(:models).with('new-access').and_return([])
    2.times { service.models }
    expect(client).to have_received(:token).once
    expect(service.connection.reload.token_set['refresh_token']).to eq('new-refresh')
  end

  it 'preserves credentials on transient renewal failure' do
    service.connection.update!(credentials: tokens.merge('expires_at' => 0).to_json)
    allow(client).to receive(:token).and_raise(Custom::Llm::ChatgptPlan::Unavailable)
    expect { service.models }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
    expect(service.connection.reload.token_set['refresh_token']).to eq('private-refresh')
  end

  it 'clears rejected tokens without switching to the paid API' do
    service.connection.update!(provider: 'chatgpt', credentials: tokens.merge('expires_at' => 0).to_json)
    allow(client).to receive(:token).and_raise(Custom::Llm::ChatgptPlan::RemoteError.new(400, 'invalid_grant'))
    expect { service.models }.to raise_error(Custom::Llm::ChatgptPlan::RemoteError)
    expect(service.connection.reload.credentials).to be_nil
    expect(service.connection.provider).to eq('chatgpt')
  end

  it 'removes stored credentials when the account membership is deleted' do
    id = service.connection.id
    membership.delete
    expect(Custom::ChatgptConnection.exists?(id)).to be(false)
    expect { service.models }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end

  it 'clears credentials even when remote revocation fails' do
    allow(client).to receive(:revoke).and_raise(Custom::Llm::ChatgptPlan::Unavailable)
    expect(service.disconnect).to eq(revoked: false)
    expect(service.connection.reload).not_to be_connected
    expect(service.connection.provider).to eq('api')
  end

  it 'produces a complete response with developer instructions and no API fallback' do
    allow(client).to receive(:models).and_return([{ 'slug' => 'test-model' }])
    allow(client).to receive(:stream) do |token, body, &emit|
      expect(token).to eq('private-access')
      expect(body[:input].first[:role]).to eq('developer')
      emit.call('type' => 'response.output_text.delta', 'delta' => 'Hello')
      emit.call('type' => 'response.completed')
    end
    expect(service.generate(messages: [{ role: 'system', content: 'Be helpful' }, { role: 'user', content: 'Hi' }]))
      .to eq(message: 'Hello', provider: 'chatgpt')
  end

  it 'preserves the explicit personal preference when reconnecting' do
    service.connection.update!(provider: 'chatgpt')
    allow(client).to receive(:token).and_return(tokens.merge('id_token' => 'identity', 'token_type' => 'Bearer', 'expires_in' => 3600))
    allow(client).to receive(:jwks).and_return({})
    identity = instance_double(Custom::Llm::ChatgptPlan::Identity, verify: { subject: 'new-subject' })
    allow(Custom::Llm::ChatgptPlan::Identity).to receive(:new).and_return(identity)
    service.connect(code: 'code', transaction: { verifier: 'verifier', redirect_uri: 'https://example.test/callback', nonce: 'nonce' })
    expect(service.connection.reload.provider).to eq('chatgpt')
    expect(service.connection.model).to eq('test-model')
  end

  it 'reports unconfirmed revocation when no revocable refresh token exists' do
    service.connection.update!(credentials: tokens.except('refresh_token').to_json)
    expect(client).not_to receive(:revoke)
    expect(service.disconnect).to eq(revoked: false)
    expect(service.connection.reload.credentials).to be_nil
  end

  it 'clears local credentials on malformed revocation responses' do
    allow(client).to receive(:revoke).and_raise(Custom::Llm::ChatgptPlan::InvalidResponse)
    expect(service.disconnect).to eq(revoked: false)
    expect(service.connection.reload.credentials).to be_nil
  end
end
