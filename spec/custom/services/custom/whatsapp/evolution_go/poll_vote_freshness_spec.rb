# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::PollVoteFreshness do
  let(:timestamp) { Time.iso8601('2026-11-29T20:00:00Z').to_i }
  let(:expected) { { voter: '5511@s.whatsapp.net', timestamp: timestamp, id: 'new-vote' } }
  let(:vote) { { 'voterJid' => '5511@s.whatsapp.net', 'votedAt' => '2026-11-29T20:00:00Z', 'voteMessageId' => 'original-vote' } }

  it 'requires the current vote ID when the timestamp is equal' do
    vote['voteMessageId'] = 'new-vote'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }.not_to raise_error
  end

  it 'rejects an earlier vote from the same second even on a legacy Go response' do
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
  end

  it 'uses milliseconds to distinguish changes in the same second' do
    expected[:timestamp_ms] = ((timestamp * 1000) + 900).to_s
    vote['votedAt'] = '2026-11-29T20:00:00.100Z'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
    vote.merge!('votedAt' => '2026-11-29T20:00:00.900Z', 'voteMessageId' => 'new-vote')
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }.not_to raise_error
  end

  it 'accepts a later vote in the same second for an out-of-order webhook' do
    expected[:timestamp_ms] = (timestamp * 1000) + 100
    vote['votedAt'] = '2026-11-29T20:00:00.900Z'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }.not_to raise_error
  end

  it 'rejects a different vote ID at the exact same millisecond' do
    expected[:timestamp_ms] = timestamp * 1000
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
  end

  it 'does not truncate malformed timestamps into plausible times' do
    expected[:timestamp_ms] = '1795982400900oops'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
  end

  it 'rejects an old successful response for the same voter' do
    vote['votedAt'] = '2026-11-29T19:59:59Z'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
  end

  it 'does not accept another voter as evidence that this event was saved' do
    vote['voterJid'] = 'another@s.whatsapp.net'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
  end

  it 'accepts newer state when an older webhook arrives out of order' do
    vote['votedAt'] = '2026-11-29T20:01:00Z'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }.not_to raise_error
  end

  it 'uses the vote ID when the webhook has no timestamp' do
    expect { described_class.verify!({ 'votes' => [vote] }, { id: 'original-vote' }) }.not_to raise_error
    expect { described_class.verify!({ 'votes' => [vote] }, { id: 'different' }) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
  end

  it 'retries when the response lacks usable freshness evidence' do
    vote['votedAt'] = 'invalid'
    expect { described_class.verify!({ 'votes' => [vote] }, expected) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending)
  end
end
