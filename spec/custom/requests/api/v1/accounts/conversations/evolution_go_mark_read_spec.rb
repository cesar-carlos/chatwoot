# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Evolution Go conversation read receipts', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:channel) { create(:channel_whatsapp, account: account, provider: 'evolution_go', sync_templates: false, validate_provider_config: false) }
  let(:inbox) { channel.inbox }
  let(:contact) { create(:contact, account: account, phone_number: '+5511999999999') }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox, source_id: '5511999999999') }
  let(:conversation) do
    create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox,
                          assignee: agent, agent_last_seen_at: 5.minutes.ago, assignee_last_seen_at: nil)
  end
  let(:path) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/update_last_seen" }
  let(:job) { Custom::Whatsapp::EvolutionGo::MarkReadJob }

  it 'only queues the six new messages once across repeated visits and leaves delivery status unchanged' do
    create(:inbox_member, user: agent, inbox: inbox)
    history = (1..253).map do |id|
      { conversation_id: conversation.id, account_id: account.id, inbox_id: inbox.id, message_type: :incoming,
        source_id: id <= 236 ? "wamid.history#{id}" : "previous#{id}", created_at: 2.days.ago }
    end
    Message.insert_all!(history) # rubocop:disable Rails/SkipsModelValidations
    ids = (1..6).map do |index|
      create(:message, account: account, conversation: conversation, created_at: index.seconds.ago, source_id: "M#{index}").source_id
    end

    expect do
      16.times do
        post path, headers: agent.create_new_auth_token, as: :json
        expect(response).to have_http_status(:ok)
      end
    end.to have_enqueued_job(job).with(channel.id, anything, ids, anything).once

    expect(conversation.reload.assignee_last_seen_at).to be_present
    expect(conversation.messages.incoming.pluck(:status).uniq).to eq(['sent'])
    expect { post path, headers: agent.create_new_auth_token, as: :json }.not_to have_enqueued_job(job)
  end

  it 'skips provider work when the upstream controller throttles a visit' do
    create(:inbox_member, user: agent, inbox: inbox)
    conversation.update!(assignee_last_seen_at: 5.minutes.ago)
    expect(Custom::Whatsapp::EvolutionGo::MarkReadService).not_to receive(:new)
    post path, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
  end

  it 'does not mark anything for a user outside the inbox' do
    create(:message, account: account, conversation: conversation, source_id: 'PRIVATE')
    expect { post path, headers: agent.create_new_auth_token, as: :json }.not_to have_enqueued_job(job)
    expect(response).to have_http_status(:unauthorized)
  end
end
