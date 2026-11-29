require 'rails_helper'

RSpec.describe Captain::Copilot::TurnService do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:thread) { create(:captain_copilot_thread, account: account, user: user) }
  let(:message) { create(:captain_copilot_message, account: account, copilot_thread: thread) }
  let(:run) { CopilotRun::Turn.create!(account: account, user: user, copilot_thread: thread, copilot_message: message) }
  let(:service) { described_class.new(run, run.claim) }
  let(:llm) do
    instance_double(RubyLLM::Chat, messages: [RubyLLM::Message.new(role: :assistant, content: { content: 'Answer' }.to_json)])
  end

  before do
    allow(ChatwootApp).to receive(:chatwoot_cloud?).and_return(true)
    create(:installation_config, name: 'CAPTAIN_OPEN_AI_API_KEY', value: 'test-key')
  end

  it 'persists the completed turn without consuming credits when BYOK was used' do
    allow(service).to receive(:llm_credential).and_return(source: :hook)

    expect { service.send(:finish, llm) }.not_to(change { account.reload.custom_attributes['captain_responses_usage'].to_i })
    expect(run.reload).to be_completed
    expect(thread.copilot_messages.assistant.last.message['content']).to eq('Answer')
  end

  it 'still charges the system credential for a completed turn' do
    allow(service).to receive(:llm_credential).and_return(source: :system)

    expect { service.send(:finish, llm) }.to change { account.reload.custom_attributes['captain_responses_usage'].to_i }.by(1)
    expect(run.reload).to be_completed
  end
end
