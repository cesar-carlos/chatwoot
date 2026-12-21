# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::MarkReadJob do
  let(:channel) { create(:channel_whatsapp, provider: 'evolution_go', sync_templates: false, validate_provider_config: false) }
  let(:peer) { '123@lid' }
  let(:client) { instance_double(Custom::Whatsapp::EvolutionGo::ApiClient) }
  let(:success) { instance_double(HTTParty::Response, success?: true) }

  before do
    allow(Custom::Whatsapp::EvolutionGo::ApiClient).to receive(:for_channel).and_return(client)
  end

  it 'deduplicates overlapping jobs before enqueue and accepts a new message while the first job is pending' do
    expect { described_class.enqueue_once(channel, peer, %w[A A B]) }.to have_enqueued_job(described_class).with(channel.id, peer, %w[A B], anything)
    expect { described_class.enqueue_once(channel, peer, %w[A B]) }.not_to have_enqueued_job(described_class)
    expect { described_class.enqueue_once(channel, peer, %w[B C]) }.to have_enqueued_job(described_class).with(channel.id, peer, ['C'], anything)
  end

  it 'keeps accepted batches, stops at rejection and releases only unconfirmed IDs for a later action' do
    ids = (1..45).map { |id| "ID#{id}" }
    expect(client).to receive(:mark_messages_read).with(number: peer, ids: ids.first(20)).ordered.and_return(success)
    rejection = instance_double(HTTParty::Response, success?: false, code: 422)
    expect(client).to receive(:mark_messages_read).with(number: peer, ids: ids[20, 20]).ordered.and_return(rejection)
    expect(Rails.logger).to receive(:warn).with(/mark read failed channel=#{channel.id} status=422 count=20/)

    perform_enqueued_jobs { described_class.enqueue_once(channel, peer, ids) }
    expect { described_class.enqueue_once(channel, peer, ids) }.to have_enqueued_job(described_class).with(channel.id, peer, ids.drop(20), anything)
  end

  it 'handles jobs queued before the upgrade and ignores already accepted IDs' do
    expect(client).to receive(:mark_messages_read).with(number: peer, ids: ['A']).once.and_return(success)
    2.times { described_class.perform_now(channel.id, peer, ['A']) }
    expect { described_class.enqueue_once(channel, peer, ['A']) }.not_to have_enqueued_job(described_class)
  end

  it 'releases the reservation after a network failure without logging the provider payload' do
    allow(client).to receive(:mark_messages_read).and_raise(Timeout::Error, 'private payload')
    expect(Rails.logger).to receive(:warn).with("[EVOLUTION_GO] mark read failed channel=#{channel.id} error=Timeout::Error")
    perform_enqueued_jobs { described_class.enqueue_once(channel, peer, ['A']) }
    expect { described_class.enqueue_once(channel, peer, ['A']) }.to have_enqueued_job(described_class)
  end

  it 'releases IDs if enqueue fails' do
    allow(described_class).to receive(:perform_later).and_return(false)
    expect(Rails.logger).to receive(:warn).with(/mark read enqueue failed/)
    described_class.enqueue_once(channel, peer, ['A'])
    allow(described_class).to receive(:perform_later).and_call_original
    expect { described_class.enqueue_once(channel, peer, ['A']) }.to have_enqueued_job(described_class)
  end
end
