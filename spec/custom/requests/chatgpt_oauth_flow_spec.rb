require 'rails_helper'

RSpec.describe 'ChatGPT web OAuth flow', type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:membership) { account.account_users.find_by!(user_id: user.id) }
  let(:headers) { user.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/chatgpt_connection" }
  let(:key) { OpenSSL::PKey::RSA.generate(2048) }
  let(:jwk) { JWT::JWK.new(key) }

  around do |example|
    with_modified_env(CHATGPT_WEB_ENABLED: 'true', CHATGPT_WEB_APPROVED: 'true', CHATGPT_WEB_CLIENT_ID: 'oaiapp_test',
                      CHATGPT_WEB_REDIRECT_URI: 'https://www.example.com/auth/chatgpt/callback',
                      CHATGPT_WEB_SCOPES: 'openid profile offline_access resource.invoke chatgpt.tokens.use.direct') { example.run }
  end

  before do
    https!
    account.update!(custom_attributes: { 'chatgpt_pilot_user_ids' => [user.id] })
  end

  def begin_login
    post url, headers: headers
    expect(response).to have_http_status(:ok)
    URI.decode_www_form(URI(response.parsed_body.fetch('url')).query).to_h
  end

  def stub_exchange(params, scope: 'chatgpt.tokens.use.direct')
    token = JWT.encode({ iss: 'https://auth.openai.com', aud: 'oaiapp_test', sub: 'subject',
                         nonce: params.fetch('nonce'), exp: 1.hour.from_now.to_i, iat: Time.current.to_i }, key, 'RS256', kid: jwk.kid)
    stub_request(:get, 'https://auth.openai.com/.well-known/jwks.json').to_return(body: { keys: [jwk.export] }.to_json)
    stub_request(:post, 'https://auth.openai.com/api/accounts/oauth/token').to_return(body: {
      access_token: 'access-fixture', refresh_token: 'refresh-fixture', id_token: token,
      expires_in: 3600, token_type: 'Bearer', scope: scope
    }.to_json)
  end

  it 'links the initiating membership with real signature validation and a single-use Redis transaction' do
    params = begin_login
    stub_exchange(params)
    get '/auth/chatgpt/callback', params: { code: 'test-code', state: params.fetch('state') }
    expect(response).to redirect_to("/app/accounts/#{account.id}/profile/settings?chatgpt_connection=connected")
    connection = Custom::ChatgptConnection.find_by!(account_user: membership)
    expect(connection.token_set['access_token']).to eq('access-fixture')
    expect(connection.provider).to eq('api')
    get '/auth/chatgpt/callback', params: { code: 'test-code', state: params.fetch('state') }
    expect(response).to redirect_to('/app?chatgpt_connection=failed')
  end

  it 'does not persist identity-only consent as a usable inference connection' do
    params = begin_login
    stub_exchange(params, scope: 'openid profile')
    get '/auth/chatgpt/callback', params: { code: 'test-code', state: params.fetch('state') }
    expect(response).to redirect_to("/app/accounts/#{account.id}/profile/settings?chatgpt_connection=failed")
    expect(Custom::ChatgptConnection.exists?(account_user: membership)).to be(false)
  end

  it 'rechecks pilot eligibility after consent' do
    params = begin_login
    account.update!(custom_attributes: {})
    get '/auth/chatgpt/callback', params: { code: 'test-code', state: params.fetch('state') }
    expect(response).to redirect_to("/app/accounts/#{account.id}/profile/settings?chatgpt_connection=failed")
    expect(WebMock).not_to have_requested(:post, 'https://auth.openai.com/api/accounts/oauth/token')
  end

  it 'handles refused consent without exchanging a code' do
    params = begin_login
    get '/auth/chatgpt/callback', params: { error: 'access_denied', state: params.fetch('state') }
    expect(response).to redirect_to("/app/accounts/#{account.id}/profile/settings?chatgpt_connection=failed")
    expect(Custom::ChatgptConnection.exists?(account_user: membership)).to be(false)
  end

  it 'redirects safely when the token endpoint returns an invalid response shape' do
    params = begin_login
    stub_request(:post, 'https://auth.openai.com/api/accounts/oauth/token').to_return(body: '[]')
    get '/auth/chatgpt/callback', params: { code: 'test-code', state: params.fetch('state') }
    expect(response).to redirect_to("/app/accounts/#{account.id}/profile/settings?chatgpt_connection=failed")
    expect(Custom::ChatgptConnection.exists?(account_user: membership)).to be(false)
  end
end
