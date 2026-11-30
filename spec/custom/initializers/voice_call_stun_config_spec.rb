require 'rails_helper'
require 'rake'

RSpec.describe 'Voice call STUN configuration initializer' do # rubocop:disable RSpec/DescribeClass
  let(:initializer) { Rails.root.join('custom/config/initializers/voice_call_stun_config.rb') }

  before do
    allow(Rails.application.config).to receive(:after_initialize).and_yield
    allow(Rake.application).to receive(:top_level_tasks).and_return([])
  end

  it 'does not access installation settings during asset precompilation' do
    allow(Rake.application).to receive(:top_level_tasks).and_return(['assets:precompile'])
    expect(InstallationConfig).not_to receive(:find_or_create_by!)

    load initializer
  end

  it 'creates the editable default during normal initialization' do
    InstallationConfig.find_by(name: 'VOICE_CALL_STUN_URLS')&.destroy!

    load initializer

    config = InstallationConfig.find_by!(name: 'VOICE_CALL_STUN_URLS')
    expect(config.value).to eq('stun:stun.l.google.com:19302')
    expect(config.locked).to be(false)
  end

  it 'initializes normally when only the Rake namespace has been loaded' do
    stub_const('Rake', Module.new)
    expect(InstallationConfig).to receive(:find_or_create_by!).with(name: 'VOICE_CALL_STUN_URLS').and_call_original

    load initializer
  end

  it 'preserves existing custom STUN settings' do
    config = InstallationConfig.find_or_initialize_by(name: 'VOICE_CALL_STUN_URLS')
    config.update!(value: 'stun:custom.example.com:3478', locked: false)

    load initializer

    expect(config.reload.value).to eq('stun:custom.example.com:3478')
  end

  it 'does not hide database connection failures during normal initialization' do
    allow(InstallationConfig).to receive(:find_or_create_by!).and_raise(ActiveRecord::ConnectionNotEstablished)

    expect { load initializer }.to raise_error(ActiveRecord::ConnectionNotEstablished)
  end
end
