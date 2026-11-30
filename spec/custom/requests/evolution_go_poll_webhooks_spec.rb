# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Evolution Go poll vote webhooks', type: :request do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'evolution_go', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'instance_name' => 'poll-instance', 'webhook_token' => 'secret',
                                                 'instance_token' => 'instance-token', 'base_url' => 'https://go.example.org' })
  end
  let(:inbox) { channel.inbox }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let!(:message) do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, source_id: 'original-poll',
                     content: 'When?', content_attributes: {
                       evolution_go_remote_jid: '5511999999999@s.whatsapp.net', test_marker: 'preserve',
                       evolution_go_interactive: { type: 'poll', options: %w[Morning Evening], maxAnswer: 1 }
                     })
  end
  let(:payload) do
    { event: 'Message', data: {
      Info: { ID: 'vote-1', Chat: '5511999999999@s.whatsapp.net', Sender: '5511999999999@s.whatsapp.net', IsFromMe: false },
      Message: { pollUpdateMessage: { pollCreationMessageKey: { ID: 'original-poll' }, vote: { encPayload: 'encrypted' } } }
    } }
  end
  let(:sync_job) { Custom::Whatsapp::EvolutionGo::PollResultsSyncJob }
  let(:results_key) { Custom::Whatsapp::EvolutionGo::PollResultsSync::ATTRIBUTE }

  def receive_vote(data = payload)
    perform_enqueued_jobs(only: Webhooks::WhatsappEventsJob) do
      post '/webhooks/evolution_go/poll-instance?token=secret', params: data, as: :json
    end
  end

  def stub_results(counts, total: 1)
    body = { pollMessageId: 'original-poll', totalVotes: total, optionCounts: counts.transform_keys { |name| Digest::SHA256.hexdigest(name) } }
    stub_request(:get, 'https://go.example.org/polls/original-poll/results')
      .with(headers: { 'apikey' => 'instance-token' })
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: body.to_json)
  end

  it 'authenticates the webhook, schedules reconciliation and updates the original message only' do
    stub_results({ 'Morning' => 1 })
    expect { receive_vote }.not_to change(Message, :count)
    expect(response).to have_http_status(:ok)
    expect(sync_job).to have_been_enqueued.with(channel.id, message.id, anything)
    expect(a_request(:get, 'https://go.example.org/polls/original-poll/results')).not_to have_been_made
    expect { sync_job.perform_now(channel.id, message.id) }
      .to have_enqueued_job(ActionCableBroadcastJob).with(anything, 'message.updated', hash_including(id: message.id))
    attrs = message.reload.content_attributes
    expect(attrs[results_key]['options']).to eq([{ 'name' => 'Morning', 'count' => 1 }, { 'name' => 'Evening', 'count' => 0 }])
    expect(attrs['test_marker']).to eq('preserve')
  end

  it 'does not enqueue an unauthenticated vote' do
    expect { post '/webhooks/evolution_go/poll-instance?token=wrong', params: payload, as: :json }
      .not_to have_enqueued_job(Webhooks::WhatsappEventsJob)
    expect(response).to have_http_status(:unauthorized)
  end

  it 'treats repeated deliveries as idempotent snapshots' do
    stub_results({ 'Morning' => 1 })
    2.times { receive_vote }
    sync_job.perform_now(channel.id, message.id)
    updated_at = message.reload.updated_at
    sync_job.perform_now(channel.id, message.id)
    expect(message.reload.updated_at).to eq(updated_at)
    expect(message.content_attributes[results_key]['total_votes']).to eq(1)
  end

  it 'reconciles changed and withdrawn votes without incrementing old totals' do
    stub_results({ 'Morning' => 1 })
    sync_job.perform_now(channel.id, message.id)
    stub_results({ 'Evening' => 1 })
    receive_vote
    sync_job.perform_now(channel.id, message.id)
    expect(message.reload.content_attributes[results_key]['options'].map { |option| option['count'] }).to eq([0, 1])
    stub_results({}, total: 0)
    receive_vote
    sync_job.perform_now(channel.id, message.id)
    expect(message.reload.content_attributes[results_key]['options'].map { |option| option['count'] }).to eq([0, 0])
  end

  it 'does not use another chat or inbox to select a poll' do
    wrong_chat = payload.deep_dup
    wrong_chat[:data][:Info][:Chat] = '120363000000@g.us'
    expect { receive_vote(wrong_chat) }.not_to have_enqueued_job(sync_job)
    other_channel = create(:channel_whatsapp, provider: 'evolution_go', sync_templates: false, validate_provider_config: false)
    expect { sync_job.perform_now(other_channel.id, message.id) }.not_to(change { message.reload.content_attributes })
  end

  it 'consumes malformed and unknown poll updates without creating placeholder messages' do
    unknown = payload.deep_dup
    unknown[:data][:Message][:pollUpdateMessage][:pollCreationMessageKey] = { ID: 'unknown' }
    expect { receive_vote(unknown) }.not_to have_enqueued_job(sync_job)
    malformed = payload.deep_dup
    malformed[:data][:Message][:pollUpdateMessage] = {}
    expect { receive_vote(malformed) }.not_to change(Message, :count)
  end

  it 'keeps the last snapshot and retries when the provider has not stored the vote yet' do
    stub_results({ 'Morning' => 1 })
    sync_job.perform_now(channel.id, message.id)
    snapshot = message.reload.content_attributes[results_key]
    stub_request(:get, 'https://go.example.org/polls/original-poll/results')
      .to_return(status: 404, headers: { 'Content-Type' => 'application/json' }, body: { error: 'No votes found for this poll' }.to_json)
    expect { sync_job.perform_now(channel.id, message.id) }.to have_enqueued_job(sync_job)
    expect(message.reload.content_attributes[results_key]).to eq(snapshot)
  end

  it 'ignores a poll deleted before the scheduled job executes' do
    receive_vote
    message.update!(content_attributes: message.content_attributes.merge(deleted: true))
    expect { sync_job.perform_now(channel.id, message.id) }.not_to(change { message.reload.content_attributes })
    expect(a_request(:get, 'https://go.example.org/polls/original-poll/results')).not_to have_been_made
  end

  it 'stops retrying after three unavailable snapshots and preserves previous totals' do
    stub_results({ 'Morning' => 1 })
    sync_job.perform_now(channel.id, message.id)
    snapshot = message.reload.content_attributes[results_key]
    request = stub_request(:get, 'https://go.example.org/polls/original-poll/results')
              .to_return(status: 404, headers: { 'Content-Type' => 'application/json' }, body: { error: 'No votes found for this poll' }.to_json)
    WebMock.reset_executed_requests!
    perform_enqueued_jobs(only: sync_job) { sync_job.perform_later(channel.id, message.id) }
    expect(request).to have_been_requested.times(3)
    expect(message.reload.content_attributes[results_key]).to eq(snapshot)
  end

  it 'supports canonical wrapped events and votes sent from the business phone' do
    canonical = {
      event: 'Message', data: {
        key: { id: 'vote-2', fromMe: true, remoteJid: '5511999999999@s.whatsapp.net' },
        message: { ephemeralMessage: { message: { pollUpdateMessage: { pollCreationMessageKey: { id: 'original-poll' } } } } }
      }
    }
    expect { receive_vote(canonical) }.to have_enqueued_job(sync_job).with(channel.id, message.id, anything)
  end

  it 'does not replace totals with malformed provider data' do
    stub_results({ 'Morning' => 1 })
    sync_job.perform_now(channel.id, message.id)
    original = message.reload.content_attributes
    stub_request(:get, 'https://go.example.org/polls/original-poll/results')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: { pollMessageId: 'wrong' }.to_json)
    expect { sync_job.perform_now(channel.id, message.id) }.to have_enqueued_job(sync_job)
    expect(message.reload.content_attributes).to eq(original)
  end

  it 'resolves newly composed polls without an explicit remote JID' do
    message.update!(content_attributes: message.content_attributes.except('evolution_go_remote_jid'))
    conversation.contact_inbox.update!(source_id: '5511999999999')
    expect { receive_vote }.to have_enqueued_job(sync_job).with(channel.id, message.id, anything)
  end

  it 'retries a stale HTTP 200 until the triggering vote is present' do
    expected = { 'id' => 'new-vote', 'voter' => '5511999999999@s.whatsapp.net', 'timestamp' => Time.iso8601('2026-11-29T20:00:00Z').to_i }
    vote = { voterJid: expected['voter'], votedAt: '2026-11-29T19:59:59Z', voteMessageId: 'old-vote',
             selectedOptions: [Digest::SHA256.hexdigest('Morning')] }
    old = { pollMessageId: message.source_id, totalVotes: 1, optionCounts: { Digest::SHA256.hexdigest('Morning') => 1 }, votes: [vote] }
    current = old.deep_merge(optionCounts: { Digest::SHA256.hexdigest('Morning') => 0, Digest::SHA256.hexdigest('Evening') => 1 },
                             votes: [vote.merge(votedAt: '2026-11-29T20:00:00Z', voteMessageId: 'new-vote')])
    request = stub_request(:get, 'https://go.example.org/polls/original-poll/results')
              .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: old.to_json)
              .then.to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: current.to_json)
    perform_enqueued_jobs(only: sync_job) { sync_job.perform_later(channel.id, message.id, expected) }
    expect(request).to have_been_requested.twice
    expect(message.reload.content_attributes[results_key]['options'].map { |option| option['count'] }).to eq([0, 1])
  end

  it 'passes sender and event time to the scheduled reconciliation' do
    timed = payload.deep_dup
    timed[:data][:Info][:Timestamp] = '2026-11-29T20:00:00Z'
    expected = hash_including('id' => 'vote-1', 'voter' => '5511999999999@s.whatsapp.net', 'timestamp' => '1795982400')
    expect { receive_vote(timed) }.to have_enqueued_job(sync_job).with(channel.id, message.id, expected)
  end

  it 'retries an earlier vote from the same second using the webhook millisecond timestamp' do
    timed = payload.deep_dup
    timed[:data][:Info][:Timestamp] = '2026-11-29T20:00:00Z'
    timed[:data][:Message][:pollUpdateMessage][:senderTimestampMS] = '1795982400900'
    receive_vote(timed)
    expected = hash_including('timestamp_ms' => '1795982400900', 'id' => 'vote-1')
    expect(sync_job).to have_been_enqueued.with(channel.id, message.id, expected)
    arguments = ActiveJob::Arguments.deserialize(enqueued_jobs.find { |job| job[:job] == sync_job }[:args])
    clear_enqueued_jobs
    vote = { voterJid: '5511999999999@s.whatsapp.net', votedAt: '2026-11-29T20:00:00.100Z',
             voteMessageId: 'earlier-vote', selectedOptions: [Digest::SHA256.hexdigest('Morning')] }
    old = { pollMessageId: message.source_id, totalVotes: 1, votes: [vote],
            optionCounts: { Digest::SHA256.hexdigest('Morning') => 1 } }
    current = old.merge(optionCounts: { Digest::SHA256.hexdigest('Evening') => 1 },
                        votes: [vote.merge(votedAt: '2026-11-29T20:00:00.900Z', voteMessageId: 'vote-1',
                                           selectedOptions: [Digest::SHA256.hexdigest('Evening')])])
    request = stub_request(:get, 'https://go.example.org/polls/original-poll/results')
              .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: old.to_json)
              .then.to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: current.to_json)
    perform_enqueued_jobs(only: sync_job) { sync_job.perform_now(*arguments) }
    expect(request).to have_been_requested.twice
    expect(message.reload.content_attributes[results_key]['options'].pluck('count')).to eq([0, 1])
  end

  it 'persists zero active voters after a withdrawal webhook without creating another message' do
    stub_results({ 'Morning' => 1 })
    sync_job.perform_now(channel.id, message.id)
    withdrawn = { pollMessageId: message.source_id, totalVotes: 1, optionCounts: {},
                  votes: [{ voteMessageId: 'vote-1', selectedOptions: [] }] }
    stub_request(:get, 'https://go.example.org/polls/original-poll/results')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: withdrawn.to_json)
    expect do
      receive_vote
      perform_enqueued_jobs(only: sync_job)
    end.not_to change(Message, :count)
    results = message.reload.content_attributes[results_key]
    expect(results['total_votes']).to eq(0)
    expect(results['options'].pluck('count')).to eq([0, 0])
    expect(results['revision']).to eq(2)
  end
end
