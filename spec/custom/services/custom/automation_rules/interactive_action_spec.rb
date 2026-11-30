# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::AutomationRules::InteractiveAction do
  let(:account) { create(:account) }
  let(:channel) { create(:channel_whatsapp, account: account, provider: 'evolution_go', sync_templates: false, validate_provider_config: false) }
  let(:inbox) { create(:inbox, account: account, channel: channel) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:interactive) { { type: 'poll', options: %w[Yes No], maxAnswer: 1 } }
  let(:params) { [{ content: 'Hello {{contact.name}}', interactive: interactive }] }
  let(:rule) { create(:automation_rule, account: account, actions: [{ action_name: described_class::NAME, action_params: params }]) }

  it 'creates an automated outgoing message through the standard action runner' do
    AutomationRules::ActionService.new(rule, account, conversation).perform
    message = conversation.messages.outgoing.last
    expect(message.content).to eq("Hello #{conversation.contact.name}")
    expect(message.private?).to be(false)
    expect(message.content_attributes).to include('automation_rule_id' => rule.id, 'evolution_go_interactive' => interactive.deep_stringify_keys)
    expect(Current.executed_by).to be_nil
  end

  it 'skips unsupported inboxes while allowing subsequent actions' do
    conversation = create(:conversation, account: account)
    rule.update!(actions: rule.actions + [{ action_name: 'add_private_note', action_params: ['Continue'] }])
    AutomationRules::ActionService.new(rule, account, conversation).perform
    expect(conversation.messages.where(private: false).chat.count).to eq(0)
    expect(conversation.messages.where(private: true).last.content).to eq('Continue')
  end

  it 'does not evaluate Liquid syntax originating from contact data a second time' do
    conversation.contact.update!(name: '{{account.name}}')
    AutomationRules::ActionService.new(rule, account, conversation).perform
    expect(conversation.messages.outgoing.last.content).to eq('Hello {{account.name}}')
  end

  it 'preserves the standard message code-block protection' do
    params.first[:content] = 'Example `{{contact.name}}`'
    AutomationRules::ActionService.new(rule, account, conversation).perform
    expect(conversation.messages.outgoing.last.content).to eq('Example `{{contact.name}}`')
  end

  it 'renders nested visible text without changing reply IDs' do
    data = { type: 'buttons', buttons: [{ type: 'reply', displayText: '{{contact.name}}', id: '{{contact.name}}' }] }
    conversation.contact.update!(name: 'Ana')
    described_class.new(rule: rule, conversation: conversation).perform([{ content: 'Choose', interactive: data }])
    button = conversation.messages.outgoing.last.content_attributes.dig('evolution_go_interactive', 'buttons', 0)
    expect(button).to include('displayText' => 'Ana', 'id' => '{{contact.name}}')
  end

  it 'validates the rendered result before persisting' do
    conversation.contact.update!(name: 'X' * 30)
    data = { type: 'buttons', buttons: [{ type: 'reply', displayText: '{{contact.name}}', id: 'yes' }] }
    expect do
      described_class.new(rule: rule, conversation: conversation).perform([{ content: 'Choose', interactive: data }])
    end.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /20 characters/)
    expect(conversation.messages.outgoing.count).to eq(0)
  end

  it 'rejects invalid actions before saving a rule' do
    invalid = build(:automation_rule, account: account,
                                      actions: [{ action_name: described_class::NAME, action_params: [{ content: 'Q', interactive: {} }] }])
    expect(invalid).not_to be_valid
    expect(invalid.errors[:actions]).to be_present
  end

  it 'executes a delayed interactive action once' do
    account.enable_features!('delayed_automations')
    conversation.update!(status: :pending)
    rule.update!(event_name: 'conversation_updated', execution_delay: 60,
                 conditions: [{ attribute_key: 'status', filter_operator: 'equal_to', values: ['pending'], query_operator: nil }])
    pending = AutomationRulePendingExecution.schedule(rule: rule, conversation: conversation)
    pending.update!(due_at: 1.minute.ago)
    2.times { AutomationRules::ProcessPendingExecutionJob.new.perform(pending.reload) }
    expect(pending.reload).to be_executed
    expect(conversation.messages.outgoing.count).to eq(1)
  end

  {
    'button' => { type: 'buttons', buttons: [{ type: 'reply', displayText: 'Sales', id: 'sales' }] },
    'list' => { type: 'list', buttonText: 'Open', sections: [{ title: 'Support', rows: [{ title: 'Sales', rowId: 'sales' }] }] },
    'carousel' => { type: 'carousel', cards: [{ body: { text: 'Offer' } }] },
    'poll' => { type: 'poll', options: %w[Yes No], maxAnswer: 1 }
  }.each do |endpoint, data|
    it "delivers the automated #{endpoint} through a simulated provider request" do
      channel.update!(provider_config: { base_url: 'https://go.example.org', instance_token: 'test-token' })
      rule.update!(actions: [{ action_name: described_class::NAME, action_params: [{ content: 'Choose', interactive: data }] }])
      AutomationRules::ActionService.new(rule, account, conversation).perform
      message = conversation.messages.outgoing.last
      message.update!(content_attributes: message.content_attributes.merge(evolution_go_remote_jid: '5511999999999@s.whatsapp.net'))
      body_key = Custom::Whatsapp::EvolutionGo::InteractiveMessage::BODY_FIELDS.fetch(data[:type])
      expected = data.except(:type).merge(body_key => 'Choose', :number => '5511999999999@s.whatsapp.net')
      request = stub_request(:post, "https://go.example.org/send/#{endpoint}")
                .with(body: expected.deep_stringify_keys)
                .to_return(status: 200, body: { data: { Info: { ID: "automation-#{endpoint}" } } }.to_json,
                           headers: { 'Content-Type' => 'application/json' })
      provider = Custom::Whatsapp::Providers::EvolutionGoService.new(whatsapp_channel: channel)
      expect(provider.send_message('5511999999999', message)).to eq("automation-#{endpoint}")
      expect(request).to have_been_requested.once
    end
  end

  [nil, [], {}, ['text'], [{ content: 'Q', interactive: { type: 'poll', options: %w[A B] }, number: 'other' }]].each do |value|
    it "rejects malformed action parameters #{value.inspect}" do
      expect { described_class.validate!(value) }.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError)
    end
  end
end
