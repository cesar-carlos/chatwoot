# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::Webhooks::EvolutionGoNormalizer do
  let(:channel) { build(:channel_whatsapp, provider: 'evolution_go', provider_config: {}) }
  let(:payload) do
    { event: 'MESSAGE', data: { Info: { ID: 'incoming', Chat: '5511999999999@s.whatsapp.net',
                                        IsFromMe: false, Timestamp: 1_699_999_999 }, Message: message } }
  end
  let(:result) { described_class.new(channel, payload).perform[:messages].first }
  let(:button) { { name: 'quick_reply', buttonParamsJSON: { display_text: 'Sales', id: 'sales' }.to_json } }

  context 'with Go oneof native buttons' do
    let(:message) do
      { interactiveMessage: { body: { text: 'Choose' }, contextInfo: { stanzaID: 'quoted' },
                              InteractiveMessage: { NativeFlowMessage: { buttons: [button] } } } }
    end

    it 'preserves visible labels and quoted message context' do
      expect(result.dig(:text, :body)).to eq("Choose\n\n[Sales]")
      expect(result[:context]).to eq(id: 'quoted')
    end
  end

  context 'with a Go oneof carousel inside a view-once wrapper' do
    let(:message) do
      { viewOnceMessage: { message: { interactiveMessage: {
        body: { text: 'Offers' }, InteractiveMessage: { CarouselMessage: { cards: [
          { header: { title: 'Plan' }, body: { text: 'Basic' },
            InteractiveMessage: { NativeFlowMessage: { buttons: [button] } } }
        ] } }
      } } } }
    end

    it 'preserves the cards and their display labels' do
      expect(result.dig(:text, :body)).to eq("Offers\n\nPlan\nBasic\n[Sales]")
    end
  end

  context 'with a Go oneof button response' do
    let(:message) { { buttonsResponseMessage: { selectedButtonID: 'sales', Response: { SelectedDisplayText: 'Sales' } } } }

    it 'uses the visible selection' do
      expect(result.dig(:text, :body)).to eq('Sales')
    end
  end

  context 'with a list response' do
    let(:message) { { listResponseMessage: { title: 'Sales', singleSelectReply: { selectedRowID: 'sales' } } } }

    it 'keeps the ID fallback for Go casing' do
      message[:listResponseMessage].delete(:title)
      expect(result.dig(:text, :body)).to eq('sales')
    end
  end

  context 'with Go response IDs without visible labels' do
    [{ buttonsResponseMessage: { selectedButtonID: 'sales' } },
     { templateButtonReplyMessage: { selectedID: 'sales' } }].each do |response|
      it "preserves #{response.keys.first}" do
        payload[:data][:Message] = response
        expect(result.dig(:text, :body)).to eq('sales')
      end
    end

    let(:message) { {} }
  end

  context 'with quoted interactive messages' do
    [{ listMessage: { title: 'Plans' } },
     { buttonsMessage: { contentText: 'Choose' } },
     { pollCreationMessageV3: { name: 'Lunch?' } }].each do |interactive|
      it "preserves context for #{interactive.keys.first}" do
        payload[:data][:Message] = interactive.deep_dup
        payload[:data][:Message].values.first[:contextInfo] = { stanzaID: 'quoted' }
        expect(result[:context]).to eq(id: 'quoted')
      end
    end

    let(:message) { {} }
  end

  context 'with malformed native button parameters' do
    let(:message) { { interactiveMessage: { body: { text: 'Choose' }, nativeFlowMessage: { buttons: [button] } } } }

    ['null', '[]', '1', 'true'].each do |json|
      it "keeps readable text for non-object JSON #{json}" do
        button[:buttonParamsJSON] = json
        expect(result.dig(:text, :body)).to eq("Choose\n\n[quick_reply]")
      end
    end
  end
end
