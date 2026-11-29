require 'rails_helper'

RSpec.describe Custom::Captain::Copilot::ResponseUsage do
  let(:account) { create(:account) }

  it 'does not debit the account for its own OpenAI credential' do
    expect do
      expect(described_class.record(account: account, credential: { source: :hook })).to be false
    end.not_to(change { account.reload.custom_attributes['captain_responses_usage'].to_i })
  end

  it 'debits one response for the system credential' do
    allow(ChatwootApp).to receive(:chatwoot_cloud?).and_return(true)
    expect do
      expect(described_class.record(account: account, credential: { source: :system })).to be true
    end.to change { account.reload.custom_attributes['captain_responses_usage'].to_i }.by(1)
  end
end
