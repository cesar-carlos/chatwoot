# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Webhooks::WavoipController, type: :request do
  let(:account) { create(:account) }
  let(:channel) { create(:channel_wavoip, account: account) }
  let(:inbox) { channel.inbox }
  let(:payload) do
    {
      type: 'CALL',
      action: 'CREATE',
      whatsapp_call_id: 'webhook_ctrl_001',
      status: 'INCOMING_RING',
      direction: 'INCOMING',
      phone: channel.phone_number
    }
  end

  describe 'POST /webhooks/wavoip' do
    it 'accepts a valid webhook_key and enqueues processing' do
      expect do
        post "/webhooks/wavoip/#{channel.webhook_key}", params: payload
      end.to have_enqueued_job(Wavoip::ProcessWebhookJob).with(inbox.id, hash_including('type' => 'CALL', 'action' => 'CREATE'))

      expect(response).to have_http_status(:accepted)
    end

    it 'preserves the provider UPDATE action from the JSON body' do
      expect do
        post "/webhooks/wavoip/#{channel.webhook_key}", params: payload.merge(action: 'UPDATE'), as: :json
      end.to have_enqueued_job(Wavoip::ProcessWebhookJob).with(inbox.id, hash_including('action' => 'UPDATE'))
    end

    it 'returns payload_too_large when the body exceeds 64KB' do
      post "/webhooks/wavoip/#{channel.webhook_key}",
           params: payload.merge(extra: 'x' * 65.kilobytes)

      expect(response).to have_http_status(:payload_too_large)
    end

    it 'keeps a wavoip reason and strips unknown payload keys' do
      expect do
        post "/webhooks/wavoip/#{channel.webhook_key}",
             params: payload.merge(reason: 'peer:rx-timeout', malicious_key: 'drop-me')
      end.to have_enqueued_job(Wavoip::ProcessWebhookJob).with(
        inbox.id,
        satisfy do |enqueued|
          enqueued.is_a?(Hash) &&
            enqueued['reason'] == 'peer:rx-timeout' &&
            !enqueued.key?('malicious_key')
        end
      )

      expect(response).to have_http_status(:accepted)
    end

    it 'strips unknown payload keys before enqueueing' do
      expect do
        post "/webhooks/wavoip/#{channel.webhook_key}",
             params: payload.merge(malicious_key: 'drop-me')
      end.to have_enqueued_job(Wavoip::ProcessWebhookJob).with(
        inbox.id,
        satisfy { |enqueued| enqueued.is_a?(Hash) && !enqueued.key?('malicious_key') && enqueued['type'] == 'CALL' }
      )

      expect(response).to have_http_status(:accepted)
    end

    it 'returns unauthorized for an invalid webhook_key' do
      post '/webhooks/wavoip/invalid-key', params: payload

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
