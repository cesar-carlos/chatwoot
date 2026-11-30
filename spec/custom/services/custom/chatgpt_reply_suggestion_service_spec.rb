require 'rails_helper'

RSpec.describe Custom::ChatgptReplySuggestionService do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:membership) { account.account_users.find_by!(user_id: user.id) }
  let(:thread) { create(:captain_copilot_thread, account: account, user: user) }
  let(:request) { create(:captain_copilot_message, account: account, copilot_thread: thread, message_type: :user) }
  let(:conversation) { create(:conversation, account: account) }
  let(:personal) { instance_double(Custom::ChatgptConnectionService, ensure_background!: nil) }
  let(:task) { instance_double(Captain::ReplySuggestionService, perform: { message: 'Suggested answer' }) }

  before do
    create(:message, conversation: conversation, account: account, message_type: :incoming)
    allow(Custom::ChatgptConnectionService).to receive(:new).with(membership).and_return(personal)
    allow(Captain::ReplySuggestionService).to receive(:new).and_return(task)
  end

  it 'persists the personal answer and restores request context' do
    described_class.new(request, conversation.display_id, membership.id).perform
    expect(thread.copilot_messages.assistant.last.message).to include('content' => 'Suggested answer', 'reply_suggestion' => true)
    expect(Custom::Llm::ChatgptPlan::Context.service).to be_nil
  end

  it 'does not publish an answer after the user cancels' do
    request.update!(message: request.message.merge('status' => 'stopped'))
    described_class.new(request, conversation.display_id, membership.id).perform
    expect(thread.copilot_messages.assistant).to be_empty
  end

  it 'fails closed for another account membership' do
    other = create(:account_user)
    expect(Captain::ReplySuggestionService).not_to receive(:new)
    described_class.new(request, conversation.display_id, other.id).perform
    expect(thread.copilot_messages.assistant.last.message['status']).to eq('failed')
  end

  it 'does not read a conversation belonging to another account' do
    other = create(:conversation)
    expect(Captain::ReplySuggestionService).not_to receive(:new)
    described_class.new(request, other.display_id + 100_000, membership.id).perform
    expect(thread.copilot_messages.assistant.last.message['status']).to eq('failed')
  end
end
