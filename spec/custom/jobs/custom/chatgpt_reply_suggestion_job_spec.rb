require 'rails_helper'

RSpec.describe Custom::ChatgptReplySuggestionJob do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:thread) { create(:captain_copilot_thread, account: account, user: user) }
  let(:request) { create(:captain_copilot_message, account: account, copilot_thread: thread) }

  it 'does nothing for a deleted request' do
    expect(Custom::ChatgptReplySuggestionService).not_to receive(:new)
    described_class.perform_now(-1, 1, 1)
  end

  it 'passes only record identifiers to the job and delegates to the service' do
    service = instance_double(Custom::ChatgptReplySuggestionService, perform: nil)
    membership = account.account_users.find_by!(user: user)
    expect(Custom::ChatgptReplySuggestionService).to receive(:new).with(request, 1, membership.id).and_return(service)
    described_class.perform_now(request.id, 1, membership.id)
  end
end
