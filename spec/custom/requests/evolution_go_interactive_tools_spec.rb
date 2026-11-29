# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Evolution Go interactive tools', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'evolution_go', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'base_url' => 'https://go.example.org', 'instance_token' => 'token' })
  end
  let(:inbox) { create(:inbox, account: account, channel: channel) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:base) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}" }
  let(:file) { fixture_file_upload('spec/assets/sample.png', 'image/png') }
  let(:message) do
    create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :outgoing, source_id: 'poll-id',
                     content_attributes: { evolution_go_interactive: { type: 'poll', options: %w[Morning Evening] } })
  end

  it 'uploads media without sending a message and retains it with the conversation' do
    expect { post "#{base}/evolution_go_media", params: { file: file }, headers: agent.create_new_auth_token }
      .not_to change(Message, :count)
    expect(response).to have_http_status(:success)
    expect(response.parsed_body['url']).to include('/rails/active_storage/blobs/')
    expect(conversation.evolution_go_interactive_media.last.blob.content_type).to eq('image/png')
  end

  it 'rejects a disguised non-media file before storing a blob' do
    invalid = fixture_file_upload('spec/assets/sample.pdf', 'image/png')
    expect { post "#{base}/evolution_go_media", params: { file: invalid }, headers: agent.create_new_auth_token }
      .not_to change(ActiveStorage::Blob, :count)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'enforces the installation upload size limit' do
    allow(GlobalConfigService).to receive(:load).with('MAXIMUM_FILE_UPLOAD_SIZE', 40).and_return(1)
    Tempfile.create(['interactive-large', '.png']) do |large_file|
      large_file.binmode
      large_file.write(File.binread(Rails.root.join('spec/assets/sample.png')) + ('x' * 1.megabyte))
      large_file.flush
      upload = Rack::Test::UploadedFile.new(large_file.path, 'image/png')
      post "#{base}/evolution_go_media", params: { file: upload }, headers: agent.create_new_auth_token
    end
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'enforces reply-assigned-only for uploads' do
    role = create(:custom_role, account: account, permissions: %w[conversation_manage conversation_reply_assigned_only])
    agent.account_users.find_by!(account: account).update!(role: :agent, custom_role: role)
    create(:inbox_member, inbox: inbox, user: agent)
    conversation.update!(assignee: nil)
    post "#{base}/evolution_go_media", params: { file: file }, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not allow uploads from another account' do
    post "#{base}/evolution_go_media", params: { file: file }, headers: create(:user).create_new_auth_token
    expect(response).not_to have_http_status(:success)
  end

  it 'maps option hashes to names without exposing voters' do
    body = {
      pollMessageId: 'poll-id', totalVotes: 2,
      optionCounts: { Digest::SHA256.hexdigest('Morning') => 2 }, voters: [{ phone: 'private' }]
    }
    stub_request(:get, 'https://go.example.org/polls/poll-id/results')
      .with(headers: { 'apikey' => 'token' })
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: body.to_json)
    get "#{base}/evolution_go_polls/#{message.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:success)
    expect(response.parsed_body).to eq('available' => true, 'total_votes' => 2, 'revision' => 1,
                                       'options' => [{ 'name' => 'Morning', 'count' => 2 }, { 'name' => 'Evening', 'count' => 0 }])
  end

  it 'distinguishes unavailable results from confirmed zero votes' do
    stub_request(:get, 'https://go.example.org/polls/poll-id/results')
      .to_return(status: 404, headers: { 'Content-Type' => 'application/json' }, body: { error: 'No votes found for this poll' }.to_json)
    get "#{base}/evolution_go_polls/#{message.id}", headers: agent.create_new_auth_token
    expect(response.parsed_body).to eq('available' => false)
  end

  it 'rejects malformed provider results' do
    stub_request(:get, 'https://go.example.org/polls/poll-id/results')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: { pollMessageId: 'another-poll' }.to_json)
    get "#{base}/evolution_go_polls/#{message.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'scopes poll lookup to the authorized conversation' do
    other = create(:conversation, account: account, inbox: inbox)
    get "/api/v1/accounts/#{account.id}/conversations/#{other.display_id}/evolution_go_polls/#{message.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'does not expose results to another account' do
    get "#{base}/evolution_go_polls/#{message.id}", headers: create(:user).create_new_auth_token
    expect(response).not_to have_http_status(:success)
    expect(a_request(:get, 'https://go.example.org/polls/poll-id/results')).not_to have_been_made
  end

  it 'does not query results for an unsent poll' do
    message.update!(source_id: nil)
    get "#{base}/evolution_go_polls/#{message.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
    expect(a_request(:get, 'https://go.example.org/polls/poll-id/results')).not_to have_been_made
  end

  it 'does not activate the tools for another provider' do
    channel.update!(provider: 'whatsapp_cloud', provider_config: channel.provider_config.merge('app_secret' => 'simulated-meta-secret'))
    post "#{base}/evolution_go_media", params: { file: file }, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'persists manual results with a monotonically increasing revision' do
    body = { pollMessageId: 'poll-id', totalVotes: 1, optionCounts: { Digest::SHA256.hexdigest('Morning') => 1 } }
    stub_request(:get, 'https://go.example.org/polls/poll-id/results')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: body.to_json)
      .then.to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: body.merge(totalVotes: 2).to_json)
    get "#{base}/evolution_go_polls/#{message.id}", headers: agent.create_new_auth_token
    expect(response.parsed_body['revision']).to eq(1)
    get "#{base}/evolution_go_polls/#{message.id}", headers: agent.create_new_auth_token
    snapshot = message.reload.content_attributes['evolution_go_poll_results']
    expect(snapshot).to eq(response.parsed_body)
    expect(snapshot['revision']).to eq(2)
    expect(snapshot['total_votes']).to eq(2)
  end
end
