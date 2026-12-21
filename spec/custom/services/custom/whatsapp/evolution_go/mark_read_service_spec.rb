# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::MarkReadService do
  let(:account) { create(:account) }
  let(:channel) do
    create(
      :channel_whatsapp,
      account: account,
      provider: 'evolution_go',
      sync_templates: false,
      validate_provider_config: false,
      provider_config: Custom::Whatsapp::EvolutionGo::ProviderConfig.build(
        'instance_name' => 'test-go-instance',
        'instance_token' => 'token',
        'mark_read_on_open' => true
      )
    )
  end
  let(:inbox) { create(:inbox, account: account, channel: channel) }
  let(:api_client) { instance_double(Custom::Whatsapp::EvolutionGo::ApiClient) }
  let(:mark_read_response) { instance_double(HTTParty::Response, success?: true, code: 200) }

  before do
    allow(Custom::Whatsapp::EvolutionGo::ApiClient).to receive(:for_channel).and_return(api_client)
  end

  it 'marks unread incoming messages using ChatJid from contact_inbox' do
    contact = create(:contact, account: account, phone_number: '+5511999999999')
    contact_inbox = create(:contact_inbox, inbox: inbox, contact: contact, source_id: '5511999999999')
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
    create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                     source_id: 'MSG1', status: :sent)

    expect(api_client).to receive(:mark_messages_read).with(
      number: '5511999999999@s.whatsapp.net',
      ids: ['MSG1']
    ).and_return(mark_read_response)

    perform_enqueued_jobs { described_class.new(conversation: conversation).perform }
  end

  it 'prefers stored WITHOUT-9 remote_jid over WITH-9 phone' do
    contact = create(
      :contact,
      account: account,
      phone_number: '+5551926346969',
      additional_attributes: {
        Custom::Whatsapp::EvolutionGo::ContactEnrichmentService::EVOLUTION_GO_REMOTE_JID_KEY =>
          '555126346969@s.whatsapp.net'
      }
    )
    contact_inbox = create(:contact_inbox, inbox: inbox, contact: contact, source_id: '5551926346969')
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
    create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                     source_id: 'MSG1', status: :sent)

    expect(api_client).to receive(:mark_messages_read).with(
      number: '555126346969@s.whatsapp.net',
      ids: ['MSG1']
    ).and_return(mark_read_response)

    perform_enqueued_jobs { described_class.new(conversation: conversation).perform }
  end

  it 'falls back to group contact_inbox source_id when phone_number is blank' do
    contact = create(:contact, account: account, phone_number: nil, identifier: '120363012345678901@g.us')
    contact_inbox = create(:contact_inbox, inbox: inbox, contact: contact, source_id: '120363012345678901@g.us')
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
    create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                     source_id: 'GROUPMSG1', status: :sent)

    expect(api_client).to receive(:mark_messages_read).with(
      number: '120363012345678901@g.us',
      ids: ['GROUPMSG1']
    ).and_return(mark_read_response)

    perform_enqueued_jobs { described_class.new(conversation: conversation).perform }
  end

  it 'marks read when mark_read_on_open is missing' do
    channel.update!(provider_config: channel.provider_config.except('mark_read_on_open'))
    contact = create(:contact, account: account, phone_number: '+5511999999999')
    contact_inbox = create(:contact_inbox, inbox: inbox, contact: contact, source_id: '5511999999999')
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
    create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                     source_id: 'MSG1', status: :sent)

    expect(api_client).to receive(:mark_messages_read).and_return(mark_read_response)

    perform_enqueued_jobs { described_class.new(conversation: conversation).perform }
  end

  describe 'read window' do
    let(:contact) { create(:contact, account: account, phone_number: '+5511999999999') }
    let(:contact_inbox) { create(:contact_inbox, inbox: inbox, contact: contact, source_id: '5511999999999') }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox) }
    let(:service) { described_class.new(conversation: conversation) }
    let(:job) { Custom::Whatsapp::EvolutionGo::MarkReadJob }

    def incoming(id, **attrs)
      create(:message, account: account, inbox: inbox, conversation: conversation, source_id: id, **attrs)
    end

    it 'only selects eligible inbound IDs in the interval, with no duplicates' do
      cutoff = 1.minute.ago
      incoming('OLD', created_at: 2.minutes.ago)
      incoming('EDGE', created_at: cutoff)
      incoming('NEW', created_at: 40.seconds.ago, status: :delivered)
      incoming('NEW', created_at: 35.seconds.ago)
      incoming('FUTURE', created_at: 1.minute.from_now)
      incoming('IMPORT', content_attributes: { history_import: true })
      incoming('OTHER', content_attributes: { evolution_remote_jid: '123@lid' })
      incoming('FAILED', status: :failed)
      incoming('READ', status: :read)
      incoming('PRIVATE', private: true)
      incoming('OUT', message_type: :outgoing)
      incoming('   ')
      incoming(nil)
      incoming('wamid.current', content_attributes: { evolution_go_remote_jid: '123@lid' })

      expect { service.perform(since: cutoff, through: Time.current) }.to have_enqueued_job(job)
        .with(channel.id, '123@lid', %w[wamid.current NEW], anything).once
    end

    it 'limits the first open in SQL and selects the latest 100 rows even for tied timestamps' do
      rows = (1..3146).map do |id|
        { conversation_id: conversation.id, account_id: account.id, inbox_id: inbox.id, source_id: "M#{id}",
          created_at: conversation.created_at, message_type: :incoming }
      end
      Message.insert_all!(rows) # rubocop:disable Rails/SkipsModelValidations
      ids = 3146.downto(3047).map { |id| "M#{id}" }

      expect(Rails.logger).not_to receive(:warn).with(/mark read/)
      expect { service.perform(since: nil) }.to have_enqueued_job(job).with(channel.id, anything, ids, anything).once
      ids.each_slice(20) do |batch|
        expect(api_client).to receive(:mark_messages_read).with(number: anything, ids: batch).ordered.and_return(mark_read_response)
      end
      perform_enqueued_jobs(only: job)
    end

    it 'respects the disabled open setting' do
      channel.update!(provider_config: channel.provider_config.merge('mark_read_on_open' => false))
      incoming('MSG1')
      expect { service.perform(since: nil) }.not_to have_enqueued_job(job)
    end
  end
end
