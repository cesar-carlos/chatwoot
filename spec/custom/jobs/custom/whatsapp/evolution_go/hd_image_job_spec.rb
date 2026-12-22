# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::HdImageJob, type: :job do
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
  let(:contact) { create(:contact, account: account, phone_number: '+5511999999999') }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox, source_id: '5511999999999') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox) }
  let(:message) do
    create(
      :message,
      account: account,
      inbox: inbox,
      conversation: conversation,
      message_type: :incoming,
      sender: contact,
      source_id: 'MEDIA-MSG-1',
      content: 'Photo caption'
    )
  end
  let(:key) { { 'remoteJid' => '5511999999999@s.whatsapp.net', 'remoteJidAlt' => '1234@lid' } }
  let(:bytes) { Rails.root.join('spec/assets/sample.png').binread }
  let(:image) { { 'fileSHA256' => Digest::SHA256.base64digest(bytes), 'mimetype' => 'image/png' } }
  let(:client) { instance_double(Custom::Whatsapp::EvolutionGo::ApiClient) }
  let(:response) { instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'base64' => Base64.strict_encode64(bytes) } }) }
  let(:args) { [channel.id, message.source_id, key, image] }

  before do
    message.update!(content_attributes: {
                      'evolution_go_remote_jid' => '1234@lid',
                      'evolution_go_media_envelope' => { 'message' => { 'imageMessage' => { 'width' => 64, 'height' => 42 } } }
                    })
    allow(Custom::Whatsapp::EvolutionGo::ApiClient).to receive(:for_channel).with(channel).and_return(client)
    allow(client).to receive(:download_media).and_return(response)
  end

  it 'defers an early HD event until the original file exists' do
    expect { described_class.perform_now(*args) }.to have_enqueued_job(described_class)
    expect(client).not_to have_received(:download_media)
  end

  context 'with the original attachment' do
    let!(:attachment) do
      message.attachments.create!(account: account, file_type: :image, meta: { 'existing' => true },
                                  file: { io: StringIO.new(Rails.root.join('spec/assets/avatar.png').binread), filename: 'photo.png' })
    end

    it 'updates the existing attachment once even after replay and preserves the caption' do
      expect { 2.times { described_class.perform_now(*args) } }.not_to change(Message, :count)
      expect(client).to have_received(:download_media).with({ message: { imageMessage: image } }.with_indifferent_access).once
      expect(message.reload.attachments).to contain_exactly(attachment)
      expect(attachment.reload.file.download).to eq(bytes)
      expect(attachment.meta).to include('evolution_go_hd' => true, 'existing' => true)
      expect(message.content).to eq('Photo caption')
    end

    it 'keeps the original on a checksum mismatch' do
      image['fileSHA256'] = 'invalid'
      expect { described_class.perform_now(*args) }.not_to(change { attachment.reload.file.blob.id })
      expect(message.reload.content_attributes['evolution_go_media_failed']).to be_nil
    end

    it 'keeps the original on an API failure' do
      allow(client).to receive(:download_media).and_raise(Custom::Whatsapp::EvolutionGo::ApiError.new('offline'))
      expect { described_class.perform_now(*args) }.not_to(change { attachment.reload.file.blob.id })
    end

    it 'rejects a lower resolution image even with a valid checksum' do
      attrs = message.content_attributes.deep_dup
      attrs['evolution_go_media_envelope']['message']['imageMessage'].merge!('width' => 1280, 'height' => 720)
      message.update!(content_attributes: attrs)
      expect { described_class.perform_now(*args) }.not_to(change { attachment.reload.file.blob.id })
    end

    it 'does not replace the image of another group participant' do
      key.merge!('remoteJid' => '111@g.us', 'participant' => 'someone@s.whatsapp.net')
      attrs = { 'evolution_go_remote_jid' => '111@g.us', 'evolution_go_participant_jid' => 'other@s.whatsapp.net' }
      message.update!(content_attributes: message.content_attributes.merge(attrs))
      described_class.perform_now(*args)
      expect(client).not_to have_received(:download_media)
    end

    it 'does not touch a different chat' do
      key['remoteJidAlt'] = '5678@lid'
      described_class.perform_now(*args)
      expect(client).not_to have_received(:download_media)
    end

    it 'does not restore a deleted message' do
      message.update!(content_attributes: message.content_attributes.merge('deleted' => true))
      described_class.perform_now(*args)
      expect(client).not_to have_received(:download_media)
    end
  end
end
