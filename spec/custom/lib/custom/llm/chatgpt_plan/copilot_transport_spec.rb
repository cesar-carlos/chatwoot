require 'rails_helper'

RSpec.describe Custom::Llm::ChatgptPlan::CopilotTransport do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:membership) { account.account_users.find_by!(user_id: user.id) }
  let(:thread) { create(:captain_copilot_thread, account: account, user: user) }
  let(:message) { create(:captain_copilot_message, account: account, copilot_thread: thread) }
  let(:run) { CopilotRun::Turn.create!(account: account, user: user, copilot_thread: thread, copilot_message: message) }
  let!(:connection) do
    Custom::ChatgptConnection.create!(account_user: membership, provider: 'chatgpt', client_id: 'test', model: 'test-model',
                                      preferences: { allow_api_dependencies: true },
                                      credentials: { access_token: 'fixture', expires_at: 1.hour.from_now.to_i }.to_json)
  end

  around do |example|
    with_modified_env(CHATGPT_WEB_ENABLED: 'true', CHATGPT_WEB_APPROVED: 'true', CHATGPT_WEB_CLIENT_ID: 'test',
                      CHATGPT_WEB_REDIRECT_URI: 'https://example.test/callback', CHATGPT_WEB_SCOPES: 'openid chatgpt.tokens.use.direct',
                      CHATGPT_WEB_BACKGROUND_APPROVED: 'true', CHATGPT_WEB_MODEL_CAPABILITIES: '{"test-model":["tools"]}') { example.run }
  end

  before do
    account.enable_features!('captain_integration', 'captain_tasks')
    account.update!(custom_attributes: { 'chatgpt_pilot_user_ids' => [user.id] })
    stub_request(:get, 'https://api.openai.com/v1/models').to_return(body: { models: [{ slug: 'test-model', visibility: 'list' }] }.to_json)
  end

  it 'persists provider selection so a queued run cannot silently change to API' do
    expect(run.context['ai_provider']).to eq('chatgpt')
    connection.update!(provider: 'api')
    expect(run.reload).to be_personal_chatgpt
    expect(run.personal_chatgpt_service.connection.id).to eq(connection.id)
  end

  it 'blocks background execution until separately approved' do
    with_modified_env(CHATGPT_WEB_BACKGROUND_APPROVED: 'false') do
      expect { run.ensure_can_continue! }.to raise_error(Captain::Copilot::LimitExceededError)
    end
  end

  it 'rechecks API dependency consent on each run continuation' do
    connection.update!(preferences: {})
    expect { run.ensure_can_continue! }.to raise_error(Captain::Copilot::LimitExceededError)
  end

  it 'rechecks membership after a job was enqueued' do
    run
    membership.delete
    expect { run.ensure_can_continue! }.to raise_error(Captain::Copilot::LimitExceededError)
  end

  it 'completes a real Copilot turn through the simulated personal transport without charging API credits' do
    output = [{ type: 'message', role: 'assistant', content: [{ type: 'output_text', text: { content: 'Hello' }.to_json }] }]
    body = "data: #{{ type: 'response.completed',
                      response: { id: 'resp_test', model: 'test-model', status: 'completed', output: output } }.to_json}\n\n"
    stub_request(:post, 'https://api.openai.com/v1/responses').to_return(body: body)
    expect(account).not_to receive(:increment_response_usage)
    Captain::Copilot::TurnService.new(run, run.claim).generate_response
    expect(run.reload).to be_completed
    expect(thread.copilot_messages.assistant.last.message['content']).to eq('Hello')
    expect(run.total_cost_usd).to eq(0)
    expect(run.cost_complete).to be(false)
    expect(WebMock).not_to have_requested(:post, %r{chat/completions})
  end

  it 'blocks queued personal work when Captain is disabled' do
    run
    account.disable_features!('captain_integration')
    expect { run.personal_chatgpt_service }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end
end
