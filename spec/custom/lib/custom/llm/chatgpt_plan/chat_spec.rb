require 'rails_helper'

RSpec.describe Custom::Llm::ChatgptPlan::Chat do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:membership) { account.account_users.find_by!(user_id: user.id) }
  let(:service) { Custom::ChatgptConnectionService.new(membership) }
  let(:chat) { described_class.new(service: service) }

  around do |example|
    with_modified_env(CHATGPT_WEB_ENABLED: 'true', CHATGPT_WEB_APPROVED: 'true', CHATGPT_WEB_CLIENT_ID: 'test',
                      CHATGPT_WEB_REDIRECT_URI: 'https://example.test/callback', CHATGPT_WEB_SCOPES: 'openid chatgpt.tokens.use.direct',
                      CHATGPT_WEB_MODEL_CAPABILITIES: '{"test-model":["tools"]}') { example.run }
  end

  before do
    account.update!(custom_attributes: { 'chatgpt_pilot_user_ids' => [user.id] })
    service.connection.update!(client_id: 'test', model: 'test-model', provider: 'chatgpt',
                               credentials: { access_token: 'fixture', expires_at: 1.hour.from_now.to_i }.to_json)
    stub_request(:get, 'https://api.openai.com/v1/models').to_return(body: { models: [{ slug: 'test-model', visibility: 'list' }] }.to_json)
  end

  def response_body(output)
    "data: #{{ type: 'response.completed', response: { id: 'resp_test', model: 'test-model', status: 'completed', output: output } }.to_json}\n\n"
  end

  def text_output
    [{ type: 'message', role: 'assistant', content: [{ type: 'output_text', text: 'Done' }] }]
  end

  it 'uses only the personal stream and preserves the terminal response' do
    stub_request(:post, 'https://api.openai.com/v1/responses').with { |request| JSON.parse(request.body)['store'] == false }
                                                              .to_return(body: response_body(text_output))
    expect(chat.ask('Hello').content).to eq('Done')
    expect(WebMock).not_to have_requested(:post, %r{chat/completions})
  end

  it 'executes a namespaced tool and returns its output in the next request' do
    tool_class = Class.new(RubyLLM::Tool) do
      description 'Read a fixture'
      def name = 'fixture'
      def execute = 'tool result'
    end
    tool = tool_class.new
    calls = [{ type: 'function_call', id: 'fc_1', call_id: 'call_1', name: 'fixture', namespace: 'chatwoot', arguments: '{}' }]
    requests = []
    stub_request(:post, 'https://api.openai.com/v1/responses').to_return do |request|
      body = JSON.parse(request.body)
      requests << body
      { body: response_body(requests.size == 1 ? calls : text_output) }
    end
    expect(chat.with_tools(tool).ask('Read').content).to eq('Done')
    expect(requests.first['tools'].first['type']).to eq('namespace')
    expect(requests.last['input']).to include(hash_including('type' => 'function_call_output', 'output' => 'tool result'))
  end

  it 'never executes a tool from a stream without completion' do
    tool = Class.new(RubyLLM::Tool) { def execute = 'unexpected' }.new
    expect(tool).not_to receive(:call)
    stub_request(:post, 'https://api.openai.com/v1/responses').to_return(body: "data: {\"type\":\"response.created\"}\n\n")
    expect { chat.with_tools(tool).ask('Read') }.to raise_error(Custom::Llm::ChatgptPlan::InvalidResponse)
  end

  it 'rejects tools when model capabilities are unconfirmed' do
    with_modified_env(CHATGPT_WEB_MODEL_CAPABILITIES: '{}') do
      tool = Class.new(RubyLLM::Tool) { def execute = 'unexpected' }.new
      expect { chat.with_tools(tool).ask('Read') }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
      expect(WebMock).not_to have_requested(:post, 'https://api.openai.com/v1/responses')
    end
  end

  it 'preserves approval requirements before executing a tool' do
    tool = Class.new(RubyLLM::Tool) do
      requires_approval
      def name = 'fixture'
      def execute = 'must wait'
    end.new
    expect(tool).not_to receive(:execute)
    calls = [{ type: 'function_call', id: 'fc_1', call_id: 'call_1', name: 'fixture', namespace: 'chatwoot', arguments: '{}' }]
    stub_request(:post, 'https://api.openai.com/v1/responses').to_return(body: response_body(calls))
    chat.with_tools(tool).ask('Perform action')
    expect(WebMock).to have_requested(:post, 'https://api.openai.com/v1/responses').once
  end

  it 'preserves inline image content without fetching external URLs' do
    input = [{ type: 'input_image', image_url: 'data:image/png;base64,YWJj' }]
    stub_request(:post, 'https://api.openai.com/v1/responses').with do |request|
      JSON.parse(request.body)['input'].any? { |item| item['content'] == input.as_json }
    end.to_return(body: response_body(text_output))
    chat.add_message(role: :user, content: input)
    expect(chat.complete.content).to eq('Done')
  end

  it 'does not retry a usage limit or silently fall back' do
    stub_request(:post, 'https://api.openai.com/v1/responses').to_return(status: 429, body: '{"error":{"code":"rate_limit_exceeded"}}')
    expect { chat.ask('Hi') }.to raise_error(Custom::Llm::ChatgptPlan::RemoteError)
    expect(WebMock).to have_requested(:post, 'https://api.openai.com/v1/responses').once
  end
end
