require 'rails_helper'

RSpec.describe 'Personal ChatGPT connections', type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:headers) { user.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/chatgpt_connection" }

  it 'reports a disabled integration without exposing credentials' do
    get url, headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('enabled' => false, 'connected' => false, 'provider' => 'api')
    expect(response.parsed_body.keys).not_to include('credentials', 'access_token', 'refresh_token')
  end

  it 'rejects unauthenticated access' do
    get url
    expect(response).to have_http_status(:unauthorized)
  end

  it 'prevents cross-account access' do
    other = create(:account)
    get "/api/v1/accounts/#{other.id}/chatgpt_connection", headers: headers
    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not start OAuth while unapproved' do
    post url, headers: headers
    expect(response).to have_http_status(:unprocessable_content)
  end

  it 'allows administrators to configure only current account members' do
    put "#{url}/pilot", params: { user_ids: [user.id] }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(account.reload.custom_attributes['chatgpt_pilot_user_ids']).to eq([user.id])
    put "#{url}/pilot", params: { user_ids: [create(:user).id] }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it 'prevents agents from configuring the pilot' do
    agent = create(:user, account: account, role: :agent)
    put "#{url}/pilot", params: { user_ids: [agent.id] }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'rejects malformed preferences and unavailable ChatGPT selection' do
    patch url, params: { provider: ['chatgpt'] }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    patch url, params: { provider: 'chatgpt', model: 'test' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it 'rejects a callback without a matching secure browser binding' do
    get '/auth/chatgpt/callback', params: { code: 'secret-code', state: 'invalid' }
    expect(response).to redirect_to('/app?chatgpt_connection=failed')
    expect(response.headers['Location']).not_to include('secret-code')
    expect(response.headers['Referrer-Policy']).to eq('no-referrer')
  end

  it 'persists only explicit boolean consent for billed dependencies and attachments' do
    patch url, params: { provider: 'api', preferences: { allow_api_dependencies: true, include_attachments: false } }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['preferences']).to eq('allow_api_dependencies' => true, 'include_attachments' => false)
    patch url, params: { provider: 'api', preferences: { allow_api_dependencies: 'true' } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    patch url, params: { provider: 'api', preferences: [] }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end
end
