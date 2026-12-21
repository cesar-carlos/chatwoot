# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::Webhooks::EvolutionGoReadReceiptNormalizer do
  let(:account) { create(:account) }
  let(:channel) do
    create(
      :channel_whatsapp,
      account: account,
      provider: 'evolution_go',
      sync_templates: false,
      validate_provider_config: false,
      provider_config: Custom::Whatsapp::EvolutionGo::ProviderConfig.build(
        'instance_name' => 'test-go-instance',
        'instance_token' => 'token'
      )
    )
  end
  let(:fixture) do
    JSON.parse(Rails.root.join('spec/fixtures/evolution_go/read_receipt.json').read)
  end

  it 'normalizes Receipt events to flat statuses' do
    result = described_class.new(channel, fixture).perform

    expect(result[:statuses].first[:id]).to eq('3EB0READRECEIPT01')
    expect(result[:statuses].first[:status]).to eq('read')
    expect(result[:statuses].first[:recipient_id]).to eq('5511999999999')
  end

  it 'ignores legacy self reads even when the type suggests an ordinary read' do
    payload = { event: 'RECEIPT', state: 'ReadSelf', data: { key: { id: 'legacy' }, type: 'read' } }
    normalizer = described_class.new(channel, payload)
    expect(normalizer.perform).to be_nil
    expect(normalizer.skip_reason).to eq(:read_self)
  end

  it 'preserves the chat kind and deduplicates IDs within a batch' do
    fixture['data'].merge!('Chat' => 'status@broadcast', 'SenderAlt' => '5511999999999@s.whatsapp.net', 'MessageIDs' => %w[a a b])
    statuses = described_class.new(channel, fixture).perform.fetch(:statuses)
    expect(statuses.pluck(:id)).to eq(%w[a b])
    expect(statuses.pluck(:chat_kind)).to eq(%w[status status])
  end

  it 'maps Delivered receipts separately from Read' do
    payload = fixture.deep_dup
    payload['state'] = 'Delivered'
    payload['data']['Type'] = 'delivered'

    result = described_class.new(channel, payload).perform

    expect(result[:statuses].first[:status]).to eq('delivered')
  end
end
