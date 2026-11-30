# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::Providers::EvolutionGoService do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'evolution_go', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'base_url' => 'https://go.example.org', 'instance_token' => 'local-token' })
  end
  let(:inbox) { create(:inbox, account: account, channel: channel) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:service) { described_class.new(whatsapp_channel: channel) }

  {
    'button' => { type: 'buttons', buttons: [{ type: 'copy', displayText: 'Copy', copyCode: 'SAVE20' }] },
    'list' => { type: 'list', buttonText: 'Open', sections: [{ title: 'Support', rows: [{ title: 'Sales', rowId: 'sales' }] }] },
    'carousel' => { type: 'carousel',
                    cards: [{ body: { text: 'Offer' }, buttons: [{ type: 'url', displayText: 'Buy', url: 'https://example.org' }] }] },
    'poll' => { type: 'poll', options: %w[Morning Evening], maxAnswer: 1 }
  }.each do |endpoint, data|
    it "delivers #{endpoint} once with the instance credentials and persists the source ID" do
      message = create(:message, conversation: conversation, inbox: inbox, account: account, message_type: :outgoing,
                                 content: 'Choose', content_attributes: {
                                   evolution_go_interactive: data, evolution_go_remote_jid: '5511999999999@s.whatsapp.net'
                                 })
      body_key = Custom::Whatsapp::EvolutionGo::InteractiveMessage::BODY_FIELDS.fetch(data[:type])
      expected_body = data.except(:type).merge(body_key => 'Choose', :number => '5511999999999@s.whatsapp.net').deep_stringify_keys
      request = stub_request(:post, "https://go.example.org/send/#{endpoint}")
                .with(headers: { 'apikey' => 'local-token' }, body: expected_body)
                .to_return(status: 200, body: { data: { Info: { ID: "interactive-#{endpoint}" } } }.to_json,
                           headers: { 'Content-Type' => 'application/json' })

      expect(service.send_message('5511999999999', message)).to eq("interactive-#{endpoint}")
      expect(message.reload.source_id).to eq("interactive-#{endpoint}")
      expect(request).to have_been_requested.once
    end
  end

  it 'does not retry a poll on timeout' do
    message = create(:message, conversation: conversation, inbox: inbox, account: account, message_type: :outgoing,
                               content: 'Choose', content_attributes: { evolution_go_interactive: { type: 'poll', options: %w[A B] } })
    request = stub_request(:post, 'https://go.example.org/send/poll').to_timeout

    expect(service.send_message('5511999999999', message)).to be_nil
    expect(message.reload).to be_failed
    expect(request).to have_been_requested.once
  end
end
