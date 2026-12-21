# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::MarkReadTracker do
  let(:channel) { create(:channel_whatsapp, provider: 'evolution_go', sync_templates: false, validate_provider_config: false) }
  let(:tracker) { described_class.new(channel) }

  it 'allows the same ID in different channels and protects a newer reservation from stale cleanup' do
    other_channel = create(:channel_whatsapp, provider: 'evolution_go', sync_templates: false, validate_provider_config: false)
    expect(tracker.reserve(['A'])).to eq(['A'])
    expect(described_class.new(other_channel).reserve(['A'])).to eq(['A'])
    tracker.release(['A'])
    newer = described_class.new(channel)
    expect(newer.reserve(['A'])).to eq(['A'])
    tracker.release(['A'])
    expect(newer.owned(['A'])).to eq(['A'])
    expect(tracker.owned(['A'])).to be_empty
  end
end
