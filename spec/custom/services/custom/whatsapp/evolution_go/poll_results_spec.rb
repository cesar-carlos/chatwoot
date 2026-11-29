# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::PollResults do
  let(:channel) { instance_double(Channel::Whatsapp, provider_config: { 'base_url' => 'https://go.example.org', 'instance_token' => 'test' }) }
  let(:message) do
    instance_double(Message, source_id: 'poll-1', outgoing?: true, private?: false, inbox: instance_double(Inbox, channel: channel),
                             content_attributes: { 'evolution_go_interactive' => { 'type' => 'poll', 'options' => %w[Yes No] } })
  end
  let(:body) do
    { pollMessageId: 'poll-1', totalVotes: 2,
      optionCounts: { Digest::SHA256.hexdigest('Yes') => 1, Digest::SHA256.hexdigest('No') => 1 },
      votes: [{ selectedOptions: %w[yes no] }, { selectedOptions: [] }] }
  end

  before do
    stub_request(:get, 'https://go.example.org/polls/poll-1/results')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: body.to_json)
  end

  it 'excludes withdrawn votes and counts a multi-choice voter only once' do
    result = described_class.new(message: message).perform
    expect(result[:total_votes]).to eq(1)
    expect(result[:options].pluck(:count)).to eq([1, 1])
  end

  context 'when all voters withdrew their choices' do
    let(:body) { super().merge(votes: [{ selectedOptions: [] }], totalVotes: 1, optionCounts: {}) }

    it 'returns zero active voters instead of the number of stored records' do
      expect(described_class.new(message: message).perform[:total_votes]).to eq(0)
    end
  end

  context 'when individual vote data is malformed' do
    let(:body) { super().merge(votes: [{ selectedOptions: nil }]) }

    it 'rejects the snapshot instead of showing a misleading count' do
      expect { described_class.new(message: message).perform }.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError)
    end
  end
end
