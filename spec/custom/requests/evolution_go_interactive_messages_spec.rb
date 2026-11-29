# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Evolution Go interactive messages', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:channel) { create(:channel_whatsapp, account: account, provider: 'evolution_go', sync_templates: false, validate_provider_config: false) }
  let(:inbox) { create(:inbox, account: account, channel: channel) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/messages" }
  let(:interactive) { { type: 'buttons', buttons: [{ type: 'reply', displayText: 'Sales', id: 'sales' }] } }
  let(:params) { { content: 'Choose', content_attributes: { evolution_go_interactive: interactive } } }

  def send_message(payload = params, user = agent)
    post url, params: payload, headers: user.create_new_auth_token, as: :json
  end

  it 'persists validated metadata through the regular messages API' do
    send_message
    expect(response).to have_http_status(:success)
    expect(conversation.messages.last.content_attributes['evolution_go_interactive']).to eq(interactive.deep_stringify_keys)
  end

  it 'rejects malformed payload before creating a message' do
    expect { send_message(params.deep_merge(content_attributes: { evolution_go_interactive: { buttons: 'invalid' } })) }
      .not_to change(conversation.messages, :count)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'does not accept a null interactive payload' do
    send_message(params.merge(content_attributes: { evolution_go_interactive: nil }))
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'rejects private notes with interactive metadata' do
    send_message(params.merge(private: true))
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'rejects incoming messages with interactive metadata' do
    send_message(params.merge(message_type: 'incoming'))
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'rejects attachment combinations before processing files' do
    send_message(params.merge(attachments: ['invalid-blob']))
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'does not allow another account to send' do
    send_message(params, create(:user))
    expect(response).not_to have_http_status(:success)
  end

  it 'does not activate interactive delivery for another provider' do
    channel.update!(provider: 'whatsapp_cloud', provider_config: channel.provider_config.merge('app_secret' => 'simulated-meta-secret'))
    send_message
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'enforces reply-assigned-only before persisting interactive metadata' do
    role = create(:custom_role, account: account, permissions: %w[conversation_manage conversation_reply_assigned_only])
    agent.account_users.find_by!(account: account).update!(role: :agent, custom_role: role)
    create(:inbox_member, inbox: inbox, user: agent)
    conversation.update!(assignee: nil)

    expect { send_message }.not_to change(conversation.messages, :count)
    expect(response).to have_http_status(:unauthorized)
  end
end
