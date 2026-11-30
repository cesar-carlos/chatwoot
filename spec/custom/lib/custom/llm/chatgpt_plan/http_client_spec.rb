require 'rails_helper'

RSpec.describe Custom::Llm::ChatgptPlan::HttpClient do
  let(:config) do
    instance_double(Custom::Llm::ChatgptPlan::Configuration,
                    ensure_ready!: nil, client_id: 'oaiapp_test', client_secret: nil, token_auth_method: 'none')
  end
  let(:client) { described_class.new(configuration: config) }

  it 'parses a streamed response without sending forbidden request fields' do
    body = { model: 'test', input: [{ role: 'user', content: 'Hi' }], store: false, stream: true }
    events_body = [
      { type: 'response.output_text.delta', delta: 'Hello' }, { type: 'response.completed' }
    ].map { |event| "data: #{event.to_json}\n\n" }.join
    stub_request(:post, 'https://api.openai.com/v1/responses')
      .with(body: body.to_json, headers: { 'Authorization' => 'Bearer private-token' }).to_return(body: events_body)
    events = []
    client.stream('private-token', body) { |event| events << event }
    expect(events.last['type']).to eq('response.completed')
  end

  it 'reports a terminal refresh error without leaking the response or token' do
    stub_request(:post, 'https://auth.openai.com/api/accounts/oauth/token')
      .to_return(status: 400, body: { error: 'invalid_grant', description: 'private-token' }.to_json)
    expect { client.token(grant_type: 'refresh_token', refresh_token: 'private-token') }.to raise_error(
      Custom::Llm::ChatgptPlan::RemoteError
    ) do |error|
      expect(error).to be_invalid_session
      expect(error.message).not_to include('private-token')
    end
  end

  it 'does not follow redirects with bearer credentials' do
    stub_request(:get, 'https://api.openai.com/v1/models').to_return(status: 302, headers: { Location: 'https://attacker.test' })
    expect { client.models('private-token') }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
    expect(WebMock).not_to have_requested(:get, 'https://attacker.test')
  end

  it 'refuses all real requests before hosted approval' do
    allow(config).to receive(:ensure_ready!).and_raise(Custom::Llm::ChatgptPlan::Unavailable)
    expect { client.models('private-token') }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
    expect(WebMock).not_to have_requested(:get, 'https://api.openai.com/v1/models')
  end

  [[], {}, { revocation_endpoint: 'https://invalid host' }].each do |discovery|
    it "rejects malformed revocation discovery #{discovery.inspect}" do
      stub_request(:get, 'https://auth.openai.com/.well-known/openid-configuration').to_return(body: discovery.to_json)
      expect { client.revoke('private-refresh') }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
    end
  end

  it 'bounds error response bodies as well as successful responses' do
    stub_request(:get, 'https://api.openai.com/v1/models').to_return(status: 500, body: 'x' * (described_class::MAX_BYTES + 1))
    expect { client.models('private-token') }.to raise_error(Custom::Llm::ChatgptPlan::InvalidResponse)
  end
end
