# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::OutboundSync do
  let(:account) { create(:account) }
  let(:channel) do
    config = Custom::Whatsapp::EvolutionGo::ProviderConfig.build(
      'instance_name' => 'sync-test', 'instance_token' => 'test', 'ignore_from_me_echo' => false
    )
    create(:channel_whatsapp, account: account, provider: 'evolution_go', sync_templates: false,
                              validate_provider_config: false, provider_config: config)
  end
  let(:inbox) { channel.inbox }
  let(:contact) { create(:contact, account: account, phone_number: '+556696971841') }
  let(:peer) { create(:contact_inbox, contact: contact, inbox: inbox, source_id: '5566996971841') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: peer) }
  let(:original) do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, content: 'rendered differently')
  end
  let(:payload) { JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone_lid_alt.json').read)['data'] }
  let(:key) { described_class.lock_key(peer.id) }

  before do
    stub_const('IndependentSenderRecord', Class.new(ApplicationRecord))
    IndependentSenderRecord.abstract_class = true
    IndependentSenderRecord.establish_connection(ActiveRecord::Base.connection_db_config)
  end

  after { IndependentSenderRecord.remove_connection }

  it 'retries the early echo without reserving its source ID and skips it once the send commits' do
    original
    sender = IndependentSenderRecord.connection
    sender.execute("SELECT pg_advisory_lock_shared(#{key})")
    begin
      expect { sync_echo }.to raise_error(MutexApplicationJob::LockAcquisitionError)
      expect(described_class.receiving(peer.id + 1) { :independent }).to eq(:independent)
    ensure
      sender.execute("SELECT pg_advisory_unlock_shared(#{key})")
    end

    Custom::Whatsapp::EvolutionGo::OutboundSourceClaim.claim!(original, payload.dig('Info', 'ID'))
    events = []
    listener = ->(event) { events << event.payload }
    ActiveSupport::Notifications.subscribed(listener, 'event.evolution_go') do
      expect { sync_echo }.not_to change(inbox.messages, :count)
    end
    expect(events).to include(hash_including(event: :echo, reason: :duplicate))
    expect(original.reload.source_id).to eq(payload.dig('Info', 'ID'))
  end

  it 'holds the lock during the provider request and releases it on failure' do
    client = instance_double(Custom::Whatsapp::EvolutionGo::ApiClient)
    allow(Custom::Whatsapp::EvolutionGo::ApiClient).to receive(:for_channel).and_return(client)
    allow(client).to receive(:send_text) do
      expect(try_echo_lock).to be(false)
      raise Timeout::Error
    end

    provider = Custom::Whatsapp::Providers::EvolutionGoService.new(whatsapp_channel: channel)
    expect { provider.send_message(peer.source_id, original) }.to raise_error(Timeout::Error)
    expect(try_echo_lock).to be(true)
  end

  def try_echo_lock
    IndependentSenderRecord.connection.select_value("SELECT pg_try_advisory_xact_lock(#{key})")
  end

  def sync_echo
    Custom::Whatsapp::EvolutionGo::PhoneOutgoingSyncService.new(channel: channel, data: payload).perform
  end
end
