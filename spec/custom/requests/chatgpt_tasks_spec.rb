require 'rails_helper'

RSpec.describe 'Personal ChatGPT editor tasks', type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:membership) { account.account_users.find_by!(user_id: user.id) }
  let(:headers) { user.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/captain/tasks/rewrite" }
  let(:body) { { content: 'helo', operation: 'fix_spelling_grammar' } }

  before do
    account.enable_features!('captain_tasks')
    account.update!(custom_attributes: { 'chatgpt_pilot_user_ids' => [user.id] })
    Custom::ChatgptConnection.create!(account_user: membership, provider: 'chatgpt', client_id: 'oaiapp_test', model: 'test',
                                      credentials: { access_token: 'fixture', expires_at: 1.hour.from_now.to_i }.to_json)
  end

  it 'does not fall back to paid API when the feature is switched off' do
    post url, params: body, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(WebMock).not_to have_requested(:post, /api.openai.com/)
  end

  it 'uses the personal adapter without API credentials and restores the request context' do
    with_modified_env(CHATGPT_WEB_ENABLED: 'true', CHATGPT_WEB_APPROVED: 'true', CHATGPT_WEB_CLIENT_ID: 'oaiapp_test',
                      CHATGPT_WEB_REDIRECT_URI: 'https://example.test/callback', CHATGPT_WEB_SCOPES: 'openid chatgpt.tokens.use.direct') do
      stub_request(:get, 'https://api.openai.com/v1/models').to_return(body: { models: [{ slug: 'test', visibility: 'list' }] }.to_json)
      stub_request(:post, 'https://api.openai.com/v1/responses').to_return(
        body: "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Hello\"}\n\ndata: {\"type\":\"response.completed\"}\n\n"
      )
      post url, params: body, headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['message']).to eq('Hello')
      expect(Custom::Llm::ChatgptPlan::Context.service).to be_nil
      expect(WebMock).not_to have_requested(:post, 'https://api.openai.com/v1/chat/completions')
    end
  end

  it 'never uses another attendants connection' do
    other = create(:user, account: account)
    post url, params: body, headers: other.create_new_auth_token, as: :json
    expect(WebMock).not_to have_requested(:post, 'https://api.openai.com/v1/responses')
  end
end
