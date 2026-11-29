require 'rails_helper'

RSpec.describe Captain::Copilot::ReplySuggestionService do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:thread) { create(:captain_copilot_thread, account: account, user: user, assistant: assistant) }
  let(:runner) do
    instance_double(
      Captain::Assistant::AgentRunnerService,
      llm_credential: { source: :hook }, last_run_result: nil, generate_response: { 'response' => 'Simulated answer' }
    )
  end
  let(:service) do
    described_class.new(assistant: assistant, conversation_id: conversation.display_id, user_id: user.id, copilot_thread_id: thread.id)
  end

  before do
    allow(ChatwootApp).to receive(:chatwoot_cloud?).and_return(true)
    create(:message, conversation: conversation, account: account, message_type: :incoming)
    thread.copilot_messages.create!(message_type: :user, message: { content: 'Suggest a reply' })
    allow(Captain::Assistant::AgentRunnerService).to receive(:new).and_return(runner)
    allow(assistant).to receive(:trusted_citation_urls).and_return({})
  end

  it 'persists a suggestion without consuming system credits for the account credential' do
    expect { service.generate_response }.not_to(change { account.reload.custom_attributes['captain_responses_usage'].to_i })
    expect(thread.copilot_messages.assistant.last.message['content']).to eq('Simulated answer')
  end

  it 'charges exactly once when the runner uses the system credential' do
    allow(runner).to receive(:llm_credential).and_return(source: :system)

    expect { 2.times { service.generate_response } }.to change { account.reload.custom_attributes['captain_responses_usage'].to_i }.by(1)
  end
end
