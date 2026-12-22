# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Webhooks::WhatsappEventsJobEvolutionGo do
  before do
    # rubocop:disable RSpec/AnyInstance -- Inbox callback stub for channel factory
    allow_any_instance_of(Inbox).to receive(:create_default_working_hours)
    # rubocop:enable RSpec/AnyInstance
    channel
  end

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
        'instance_token' => 'token'
      )
    )
  end
  let(:inbox) { channel.inbox }

  describe 'album and HD companion routing' do
    let(:job) { Custom::Whatsapp::EvolutionGo::HdImageJob }
    let(:payload) do
      { evolution_go_instance_name: 'test-go-instance', channel_id: channel.id, event: 'Message',
        data: { Info: { ID: 'child', Chat: '5511999999999@s.whatsapp.net', SenderAlt: '1234@lid', IsFromMe: false },
                Message: body } }
    end
    let(:body) do
      { associatedChildMessage: { message: { imageMessage: { fileSHA256: 'digest', mediaKey: 'key', JPEGThumbnail: 'preview' } } },
        base64: 'large inline data',
        messageContextInfo: { messageAssociation: { associationType: 10, parentMessageKey: { ID: 'original', fromMe: true } } } }
    end

    it 'only enqueues a compact upgrade for the parent without opening a conversation' do
      expect { Webhooks::WhatsappEventsJob.perform_now(payload) }.to have_enqueued_job(job)
        .with(channel.id, 'original', hash_including('remoteJidAlt' => '1234@lid'), { 'fileSHA256' => 'digest', 'mediaKey' => 'key' })
      expect(inbox.conversations).to be_empty
      expect(inbox.messages).to be_empty
    end

    it 'delivers a real album member with its caption and schedules its regular download only once' do
      payload[:data][:Info].merge!(ID: 'original', Timestamp: Time.current.to_i)
      payload[:data][:Message] = { imageMessage: { caption: 'Photo', mimetype: 'image/jpeg' },
                                   messageContextInfo: { messageAssociation: { associationType: 1, parentMessageKey: { ID: 'album' } } } }
      expect { 2.times { Webhooks::WhatsappEventsJob.perform_now(payload) } }
        .to have_enqueued_job(Custom::Whatsapp::EvolutionGo::MediaDownloadJob).once
      expect(inbox.messages.pluck(:source_id, :content)).to eq([%w[original Photo]])
    end

    it 'upgrades the album member in place through both real media jobs, including redelivery' do
      original = payload.deep_dup
      original[:data][:Info].merge!(ID: 'original', Timestamp: Time.current.to_i)
      original[:data][:Message] = { imageMessage: { caption: 'Photo', mimetype: 'image/png', width: 64, height: 42 },
                                    messageContextInfo: { messageAssociation: { associationType: 1, parentMessageKey: { ID: 'album' } } } }
      hd = Rails.root.join('spec/assets/sample.png').binread
      body[:associatedChildMessage][:message][:imageMessage].merge!(fileSHA256: Digest::SHA256.base64digest(hd), mimetype: 'image/png')
      client = instance_double(Custom::Whatsapp::EvolutionGo::ApiClient)
      allow(Custom::Whatsapp::EvolutionGo::ApiClient).to receive(:for_channel).and_return(client)
      allow(client).to receive(:download_media) do |envelope|
        bytes = envelope.dig(:message, :imageMessage, :mediaKey) ? hd : Rails.root.join('spec/assets/avatar.png').binread
        instance_double(HTTParty::Response, success?: true, parsed_response: { 'base64' => Base64.strict_encode64(bytes) })
      end

      perform_enqueued_jobs(only: [Custom::Whatsapp::EvolutionGo::MediaDownloadJob, job]) do
        [original, payload, payload].each { |event| Webhooks::WhatsappEventsJob.perform_now(event) }
      end

      expect(inbox.messages.pluck(:source_id, :content)).to eq([%w[original Photo]])
      expect(inbox.messages.first.attachments.sole.file.download).to eq(hd)
      expect(client).to have_received(:download_media).twice
    end

    it 'consumes album headers without opening a conversation or scheduling an upgrade' do
      payload[:data][:Message] = { albumMessage: { expectedImageCount: 2 }, messageContextInfo: {} }
      expect { Webhooks::WhatsappEventsJob.perform_now(payload) }.not_to have_enqueued_job(job)
      expect(inbox.conversations).to be_empty
      expect(inbox.messages).to be_empty
    end

    it 'does not guess a parent for a malformed HD companion' do
      body[:messageContextInfo][:messageAssociation].delete(:parentMessageKey)
      expect { Webhooks::WhatsappEventsJob.perform_now(payload) }.not_to have_enqueued_job(job)
      expect(inbox.messages).to be_empty
    end
  end

  describe 'receipt routing' do
    let(:job) { Custom::Whatsapp::Evolution::DeferredStatusJob }
    let(:payload) do
      JSON.parse(Rails.root.join('spec/fixtures/evolution_go/read_receipt.json').read)
          .merge('evolution_go_instance_name' => 'test-go-instance', 'channel_id' => channel.id)
    end

    def deliver_receipt(chat, ids)
      payload['data'].merge!('Chat' => chat, 'MessageIDs' => ids, 'SenderAlt' => '5511999999999@s.whatsapp.net')
      Webhooks::WhatsappEventsJob.perform_now(payload)
    end

    it 'does not defer missing receipts from ignored groups or status broadcasts' do
      expect do
        deliver_receipt('123@g.us', %w[group1 group2])
        deliver_receipt('status@broadcast', ['story'])
      end.not_to have_enqueued_job(job)
    end

    it 'still updates an existing row in a mixed batch after group settings change' do
      existing = create(:message, inbox: inbox, account: account, source_id: 'known', status: :delivered, message_type: :outgoing)
      expect { deliver_receipt('123@g.us', %w[unknown known]) }.not_to have_enqueued_job(job)
      expect(existing.reload.status).to eq('read')
    end

    it 'defers allowed chats and direct receipts including those from linked devices' do
      channel.update!(provider_config: channel.provider_config.merge('ignore_groups' => false, 'ignore_status' => false))
      payload['data']['IsFromMe'] = true
      expect do
        deliver_receipt('123@g.us', ['group'])
        deliver_receipt('status@broadcast', ['story'])
        deliver_receipt('123@lid', ['direct'])
      end.to have_enqueued_job(job).exactly(3).times
    end

    it 'filters an ignored inbound group on the fallback path without logging a warning' do
      data = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_inbound.json').read)
      data['data']['Info']['Chat'] = '123@g.us'
      allow(Rails.logger).to receive(:debug)
      allow(Rails.logger).to receive(:warn)
      Webhooks::WhatsappEventsJob.new.process_without_lock(payload.merge(data))
      expect(Rails.logger).to have_received(:debug).with(a_string_including('reason=group_ignored'))
      expect(Rails.logger).not_to have_received(:warn).with(a_string_including('[EVOLUTION_GO] skipped'))
    end

    it 'separates expected self reads from malformed receipts' do
      allow(Rails.logger).to receive(:warn)
      allow(Rails.logger).to receive(:debug)
      payload['state'] = 'ReadSelf'
      expect { deliver_receipt('123@lid', ['self']) }.not_to have_enqueued_job(job)
      expect(Rails.logger).to have_received(:debug).with(a_string_including('reason=read_self'))
      expect(Rails.logger).not_to have_received(:warn).with(a_string_including('[EVOLUTION_GO] skipped'))
      deliver_receipt('123@lid', [])
      expect(Rails.logger).to have_received(:warn).with(a_string_including('normalizer returned blank'))
    end
  end

  it 'dispatches MESSAGE events through the normalizer' do
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_inbound.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect(Custom::Whatsapp::Webhooks::EvolutionGoNormalizer).to receive(:new)
      .with(channel, hash_including('event' => 'MESSAGE'))
      .and_call_original

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.to change(Message, :count).by(1)
  end

  it 'persists a Go native button message once when its webhook is redelivered' do
    payload = {
      event: 'MESSAGE', evolution_go_instance_name: 'test-go-instance', channel_id: channel.id,
      data: { Info: { ID: 'native-inbound', Chat: '5511999999999@s.whatsapp.net',
                      IsFromMe: false, Timestamp: Time.current.to_i }, Message: {
                        interactiveMessage: { body: { text: 'Choose' }, InteractiveMessage: { NativeFlowMessage: {
                          buttons: [{ name: 'quick_reply', buttonParamsJSON: { display_text: 'Sales', id: 'sales' }.to_json }]
                        } } }
                      } }
    }

    expect { Webhooks::WhatsappEventsJob.perform_now(payload) }.to change(Message, :count).by(1)
    expect(inbox.messages.find_by!(source_id: 'native-inbound').content).to eq("Choose\n\n[Sales]")
    expect { Webhooks::WhatsappEventsJob.perform_now(payload) }.not_to change(Message, :count)
  end

  it 'dispatches READ_RECEIPT events as statuses' do
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/read_receipt.json').read)
    payload['event'] = 'READ_RECEIPT'
    conversation = create(:conversation, account: account, inbox: inbox)
    existing = create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :outgoing,
      source_id: '3EB0READRECEIPT01',
      status: :delivered
    )

    normalized = Custom::Whatsapp::Webhooks::EvolutionGoReadReceiptNormalizer.new(channel, payload).perform
    expect(normalized).to be_present

    Custom::Whatsapp::EvolutionGo::InboundMessageProcessor.process(
      channel,
      normalized.merge(phone_number: channel.phone_number)
    )

    expect(existing.reload.status).to eq('read')
  end

  it 'routes READ_RECEIPT events through the read receipt normalizer in the job' do
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/read_receipt.json').read)
    payload['event'] = 'READ_RECEIPT'
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect(Custom::Whatsapp::Webhooks::EvolutionGoReadReceiptNormalizer).to receive(:new)
      .with(channel, hash_including('event' => 'READ_RECEIPT'))
      .and_call_original

    Webhooks::WhatsappEventsJob.perform_now(job_payload)
  end

  it 'enqueues group metadata fetch for legacy GROUP events when groups are enabled' do
    channel.update!(
      provider_config: channel.provider_config.merge('ignore_groups' => false)
    )
    payload = {
      'event' => 'GROUP',
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id,
      'data' => { 'groupJid' => '120363012345678901@g.us' }
    }

    expect(Custom::Whatsapp::Evolution::GroupMetadataFetchJob).to receive(:perform_later)
      .with(channel.id, '120363012345678901@g.us')

    Webhooks::WhatsappEventsJob.perform_now(payload)
  end

  it 'enqueues group metadata fetch for GroupInfo events using data.JID' do
    channel.update!(
      provider_config: channel.provider_config.merge('ignore_groups' => false)
    )
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/webhook_group_info.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect(Custom::Whatsapp::Evolution::GroupMetadataFetchJob).to receive(:perform_later)
      .with(channel.id, '120363012345678901@g.us')

    Webhooks::WhatsappEventsJob.perform_now(job_payload)
  end

  it 'warms cache from JoinedGroup payload name and enqueues metadata fetch' do
    channel.update!(
      provider_config: channel.provider_config.merge('ignore_groups' => false)
    )
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/webhook_joined_group.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )
    metadata_service = instance_double(Custom::Whatsapp::Evolution::GroupMetadataService)
    allow(Custom::Whatsapp::Evolution::GroupMetadataService).to receive(:new)
      .with(channel: channel)
      .and_return(metadata_service)

    expect(metadata_service).to receive(:warm_cache_from_name!)
      .with('120363012345678901@g.us', 'NortAgro Suporte')
    expect(metadata_service).to receive(:schedule_metadata_fetch!)
      .with('120363012345678901@g.us')
    expect(Custom::Whatsapp::Evolution::GroupMetadataFetchJob).not_to receive(:perform_later)

    Webhooks::WhatsappEventsJob.perform_now(job_payload)
  end

  it 'dedups GroupMetadataFetchJob when GroupInfo events burst' do
    channel.update!(
      provider_config: channel.provider_config.merge('ignore_groups' => false)
    )
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/webhook_group_info.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect(Custom::Whatsapp::Evolution::GroupMetadataFetchJob).to receive(:perform_later)
      .with(channel.id, '120363012345678901@g.us')
      .once

    2.times { Webhooks::WhatsappEventsJob.perform_now(job_payload) }
  end

  it 'skips GROUP events when ignore_groups is enabled' do
    payload = {
      'event' => 'GROUP',
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id,
      'data' => { 'groupJid' => '120363012345678901@g.us' }
    }

    expect(Custom::Whatsapp::Evolution::GroupMetadataFetchJob).not_to receive(:perform_later)

    Webhooks::WhatsappEventsJob.perform_now(payload)
  end

  it 'skips GroupInfo events when ignore_groups is enabled' do
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/webhook_group_info.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect(Custom::Whatsapp::Evolution::GroupMetadataFetchJob).not_to receive(:perform_later)

    Webhooks::WhatsappEventsJob.perform_now(job_payload)
  end

  it 'syncs phone-sent SendMessage events into the existing conversation' do
    config = channel.provider_config.merge('ignore_from_me_echo' => false)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config

    contact = create(:contact, account: account, phone_number: '+556696971841', name: 'Cesar Carlos')
    contact_inbox = create(:contact_inbox, contact: contact, inbox: inbox, source_id: '5566996971841')
    create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)

    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.to change(Message, :count).by(1)
                                  .and not_change(Conversation, :count)
      .and not_change(ContactInbox, :count)

    message = Message.find_by!(source_id: payload.dig('data', 'Info', 'ID'))
    expect(message.conversation.contact_inbox).to eq(contact_inbox)
    expect(message.content).to eq('Mensagem enviada pelo celular')
  end

  it 'syncs phone-sent SendMessage events when ignore_from_me_echo is disabled' do
    config = channel.provider_config.merge('ignore_from_me_echo' => false)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone.json').read)
    payload['data']['Info']['ID'] = '3EB0PHONE-SENT-002'
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.to change(Message, :count).by(1)

    message = Message.find_by!(source_id: '3EB0PHONE-SENT-002')
    aggregate_failures do
      expect(message.outgoing?).to be(true)
      expect(message.content).to eq('Mensagem enviada pelo celular')
      expect(message.source_id).to eq('3EB0PHONE-SENT-002')
      expect(message.content_attributes['phone_sent']).to be(true)
      expect(message.content_attributes['external_echo']).to be(true)
    end
  end

  it 'ignores SendMessage events when ignore_from_me_echo is enabled' do
    config = channel.provider_config.merge('ignore_from_me_echo' => true)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.not_to change(Message, :count)
  end

  it 'syncs phone-sent SendMessage to group when ignore_from_me_echo and ignore_groups are disabled' do
    config = channel.provider_config.merge('ignore_from_me_echo' => false, 'ignore_groups' => false)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config

    group_jid = '120363012345678901@g.us'
    contact = create(
      :contact,
      account: account,
      phone_number: nil,
      identifier: group_jid,
      name: 'Support Team (GROUP)',
      additional_attributes: {
        Custom::Whatsapp::Evolution::GroupKeys::IS_WHATSAPP_GROUP_KEY => true,
        Custom::Whatsapp::Evolution::GroupKeys::EVOLUTION_GROUP_JID_KEY => group_jid
      }
    )
    contact_inbox = create(:contact_inbox, contact: contact, inbox: inbox, source_id: group_jid)
    create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)

    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone_group.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.to change(Message, :count).by(1)

    message = Message.find_by!(source_id: '3EB0PHONEGRP00001')
    aggregate_failures do
      expect(message.outgoing?).to be(true)
      expect(message.content).to eq('Mensagem enviada pelo celular para o grupo')
      expect(message.content_attributes['phone_sent']).to be(true)
      expect(message.content_attributes['external_echo']).to be(true)
      expect(message.conversation.contact_inbox).to eq(contact_inbox)
    end
  end

  it 'syncs MESSAGE fromMe to group when ignore_from_me_echo and ignore_groups are disabled' do
    config = channel.provider_config.merge('ignore_from_me_echo' => false, 'ignore_groups' => false)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config

    group_jid = '120363012345678901@g.us'
    contact = create(
      :contact,
      account: account,
      phone_number: nil,
      identifier: group_jid,
      name: 'Support Team (GROUP)',
      additional_attributes: {
        Custom::Whatsapp::Evolution::GroupKeys::IS_WHATSAPP_GROUP_KEY => true,
        Custom::Whatsapp::Evolution::GroupKeys::EVOLUTION_GROUP_JID_KEY => group_jid
      }
    )
    contact_inbox = create(:contact_inbox, contact: contact, inbox: inbox, source_id: group_jid)
    create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)

    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone_group.json').read)
    payload['event'] = 'Message'
    payload['data']['Info']['ID'] = '3EB0PHONEGRPMSG01'
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.to change(Message, :count).by(1)

    message = Message.find_by!(source_id: '3EB0PHONEGRPMSG01')
    aggregate_failures do
      expect(message.outgoing?).to be(true)
      expect(message.content).to eq('Mensagem enviada pelo celular para o grupo')
      expect(message.content_attributes['phone_sent']).to be(true)
      expect(message.content_attributes['external_echo']).to be(true)
      expect(message.conversation.contact_inbox).to eq(contact_inbox)
    end
  end

  it 'skips SendMessage to group when ignore_groups is enabled' do
    config = channel.provider_config.merge('ignore_from_me_echo' => false, 'ignore_groups' => true)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config

    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone_group.json').read)
    payload['data']['Info']['ID'] = '3EB0PHONEGRPIGNO1'
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.not_to change(Message, :count)
  end

  it 'skips MESSAGE fromMe to group when ignore_from_me_echo is enabled' do
    config = channel.provider_config.merge('ignore_from_me_echo' => true, 'ignore_groups' => false)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config

    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_send_phone_group.json').read)
    payload['event'] = 'Message'
    payload['data']['Info']['ID'] = '3EB0PHONEGRPECHO1'
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.not_to change(Message, :count)
  end

  it 'soft deletes via MESSAGE protocol revoke' do
    conversation = create(:conversation, account: account, inbox: inbox)
    existing = create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :incoming,
      source_id: '3EB0DELETEDMSG123',
      content: 'will be deleted'
    )
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_revoke.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    Webhooks::WhatsappEventsJob.perform_now(job_payload)

    existing.reload
    expect(existing.content_attributes['deleted']).to be(true)
  end

  it 'consumes revoke without soft-delete when mark_inbound_deleted is disabled' do
    channel.update!(
      provider_config: channel.provider_config.merge('mark_inbound_deleted' => false)
    )
    conversation = create(:conversation, account: account, inbox: inbox)
    existing = create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :incoming,
      source_id: '3EB0DELETEDMSG123',
      content: 'will stay'
    )
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_revoke.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.not_to change(Message, :count)

    existing.reload
    expect(existing.content_attributes['deleted']).not_to be(true)
    expect(existing.content).to eq('will stay')
  end

  it 'updates content via MESSAGE protocol edit' do
    conversation = create(:conversation, account: account, inbox: inbox)
    existing = create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :incoming,
      source_id: 'AC9A902ED6D1458D0A9FB5C4023580E7',
      content: 'original'
    )
    payload = JSON.parse(Rails.root.join('spec/fixtures/evolution_go/message_edit.json').read)
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    Webhooks::WhatsappEventsJob.perform_now(job_payload)

    existing.reload
    expect(existing.content).to include('Texto atualizado pelo cliente')
    expect(existing.content_attributes['edited']).to be(true)
  end

  it 'does not create unsupported placeholder for secretEncryptedMessage edits' do
    conversation = create(:conversation, account: account, inbox: inbox)
    create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :incoming,
      source_id: 'ACE6C86D3693CAD6E8EDEA53051A87BA',
      content: 'Teste edição'
    )
    payload = JSON.parse(
      Rails.root.join('spec/fixtures/evolution_go/message_edit_secret_encrypted.json').read
    )
    job_payload = payload.merge(
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id
    )

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.not_to change(Message, :count)

    expect(inbox.messages.where(content: '[Unsupported message type]')).to be_empty
  end

  it 'skips leftover protocolMessage-only MESSAGE events without creating a bubble' do
    job_payload = {
      'event' => 'MESSAGE',
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id,
      'data' => {
        'Info' => {
          'ID' => 'PROTO-NOISE-JOB-1',
          'Chat' => '5511999999999@s.whatsapp.net',
          'IsFromMe' => false,
          'Timestamp' => 1_699_999_999
        },
        'Message' => {
          'protocolMessage' => {
            'type' => 3,
            'typeName' => 'EPHEMERAL_SETTING'
          }
        }
      }
    }

    expect do
      Webhooks::WhatsappEventsJob.perform_now(job_payload)
    end.not_to change(Message, :count)

    expect(inbox.messages.where(content: '[Unsupported message type]')).to be_empty
  end

  it 'processes SEND_MESSAGE revoke even when ignore_from_me_echo is enabled' do
    config = channel.provider_config.merge('ignore_from_me_echo' => true)
    channel.update_columns(provider_config: config) # rubocop:disable Rails/SkipsModelValidations
    channel.provider_config = config

    conversation = create(:conversation, account: account, inbox: inbox)
    existing = create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :outgoing,
      source_id: '3EB0PHONE-DELETE-1',
      content: 'delete me'
    )
    payload = {
      'event' => 'SEND_MESSAGE',
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id,
      'data' => {
        'Info' => {
          'ID' => 'PROTOCOL-PHONE-REVOKE',
          'Chat' => '5511999999999@s.whatsapp.net',
          'IsFromMe' => true
        },
        'Message' => {
          'protocolMessage' => {
            'type' => 'REVOKE',
            'key' => {
              'id' => '3EB0PHONE-DELETE-1',
              'remoteJid' => '5511999999999@s.whatsapp.net',
              'fromMe' => true
            }
          }
        }
      }
    }

    Webhooks::WhatsappEventsJob.perform_now(payload)

    expect(existing.reload.content_attributes['deleted']).to be(true)
  end

  it 'applies reactionMessage onto the target message without creating a new message' do
    conversation = create(:conversation, account: account, inbox: inbox)
    existing = create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :outgoing,
      source_id: 'TARGETMSG-REACT',
      content: 'Hello'
    )

    payload = {
      'event' => 'MESSAGE',
      'evolution_go_instance_name' => 'test-go-instance',
      'channel_id' => channel.id,
      'data' => {
        'key' => {
          'remoteJid' => '5511999999999@s.whatsapp.net',
          'fromMe' => false,
          'id' => 'REACTION-JOB-1'
        },
        'message' => {
          'reactionMessage' => {
            'text' => '👍',
            'key' => {
              'id' => 'TARGETMSG-REACT',
              'remoteJid' => '5511999999999@s.whatsapp.net',
              'fromMe' => true
            }
          }
        }
      }
    }

    expect do
      Webhooks::WhatsappEventsJob.perform_now(payload)
    end.not_to change(Message, :count)

    reactions = existing.reload.content_attributes['reactions']
    expect(reactions.size).to eq(1)
    expect(reactions.first['emoji']).to eq('👍')
  end

  it 'delegates unknown evolution_go channels to super without dropping' do
    payload = {
      'event' => 'MESSAGE',
      'evolution_go_instance_name' => 'missing',
      'channel_id' => 0,
      'phone_number' => channel.phone_number,
      'contacts' => [{ 'wa_id' => '5511999999999', 'profile' => { 'name' => 'Test' } }],
      'messages' => [{
        'from' => '5511999999999',
        'id' => 'msg-1',
        'timestamp' => '1',
        'type' => 'text',
        'text' => { 'body' => 'hello' }
      }]
    }

    expect do
      Webhooks::WhatsappEventsJob.perform_now(payload)
    end.to change(Message, :count).by(1)
  end
end
