require 'rails_helper'

RSpec.describe CopilotRun do
  let(:account) { create(:account) }
  let(:run) { CopilotRun::Turn.new(account: account) }

  before do
    account.enable_features!('captain_integration')
    allow(account).to receive(:usage_limits).and_return(captain: { responses: { current_available: 0 } })
  end

  it 'allows BYOK runs when system credits are exhausted' do
    allow(Custom::Llm::AccountCredential).to receive(:using_account_hook?).with(account).and_return(true)

    expect { run.ensure_can_continue! }.not_to raise_error
  end

  it 'still blocks BYOK runs when Captain is disabled' do
    account.disable_features!('captain_integration')
    allow(Custom::Llm::AccountCredential).to receive(:using_account_hook?).with(account).and_return(true)

    expect { run.ensure_can_continue! }.to raise_error(Captain::Copilot::LimitExceededError, I18n.t('captain.copilot_disabled'))
  end

  it 'keeps the credit limit for system credentials' do
    allow(Custom::Llm::AccountCredential).to receive(:using_account_hook?).with(account).and_return(false)

    expect { run.ensure_can_continue! }.to raise_error(Captain::Copilot::LimitExceededError, I18n.t('captain.copilot_limit'))
  end
end
