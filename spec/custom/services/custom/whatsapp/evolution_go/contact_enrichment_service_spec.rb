# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::ContactEnrichmentService do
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
  let(:contact) { create(:contact, account: account, phone_number: '+5511999999999', name: '5511999999999') }
  let(:api_client) { instance_double(Custom::Whatsapp::EvolutionGo::ApiClient) }

  before do
    allow(Custom::Whatsapp::EvolutionGo::ApiClient).to receive(:for_channel).and_return(api_client)
  end

  def stub_user_check(exists: true)
    allow(api_client).to receive(:user_check).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: {
          'data' => {
            'Users' => [
              {
                'Query' => '+5511999999999@s.whatsapp.net',
                'IsInWhatsapp' => exists,
                'JID' => '5511999999999@s.whatsapp.net'
              }
            ]
          },
          'message' => 'success'
        }
      )
    )
  end

  it 'parses IsInWhatsapp from user/check and attaches avatar from base64' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )

    png = Base64.strict_encode64(
      "\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xDE" \
      "\x00\x00\x00\x0cIDATx\x9Cc\xF8\x0F\x00\x00\x01\x01\x00\x05\x18\xD8N\x00\x00\x00\x00IEND\xAEB`\x82"
    )
    allow(api_client).to receive(:user_avatar).with(number: '5511999999999', preview: true).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: { 'success' => true, 'avatar' => png }
      )
    )

    described_class.new(channel: channel, contact: contact, force: true).perform

    expect(contact.reload.avatar).to be_attached
    expect(contact.additional_attributes['evolution_go_enriched_at']).to be_present
  end

  it 'does not fetch avatar when IsInWhatsapp is false' do
    stub_user_check(exists: false)
    expect(api_client).not_to receive(:user_avatar)

    described_class.new(channel: channel, contact: contact, force: false).perform

    expect(contact.reload.avatar).not_to be_attached
  end

  it 'still looks up the profile when user/check rejects the phone but a LID is stored' do
    contact.update!(identifier: '279224615219224@lid')
    stub_user_check(exists: false)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    allow(api_client).to receive(:user_avatar).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => {} })
    )

    described_class.new(channel: channel, contact: contact, force: false).perform

    expect(api_client).to have_received(:user_info).with(numbers: ['279224615219224@lid'])
  end

  it 'downloads avatar inline on force when avatar response contains an HTTP URL' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    allow(api_client).to receive(:user_avatar).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: { 'data' => { 'url' => 'https://cdn.example.com/avatar.jpg' } }
      )
    )
    expect(Avatar::AvatarFromUrlJob).to receive(:perform_now).with(contact, 'https://cdn.example.com/avatar.jpg')

    described_class.new(channel: channel, contact: contact, force: true).perform
  end

  it 'retries /user/avatar on timeout when force is true' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    allow(Kernel).to receive(:sleep)

    call_count = 0
    allow(api_client).to receive(:user_avatar) do
      call_count += 1
      raise Custom::Whatsapp::EvolutionGo::ApiError, 'POST /user/avatar: Net::ReadTimeout' if call_count < 3

      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: { 'data' => { 'url' => 'https://cdn.example.com/retry-avatar.jpg' } }
      )
    end
    expect(Avatar::AvatarFromUrlJob).to receive(:perform_now).with(contact, 'https://cdn.example.com/retry-avatar.jpg')

    described_class.new(
      channel: channel,
      contact: contact,
      remote_jid: '5511999999999@s.whatsapp.net',
      force: true
    ).perform
  end

  it 'applies short timeout cooldown after /user/avatar network timeout' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    allow(api_client).to receive(:user_avatar).and_raise(
      Custom::Whatsapp::EvolutionGo::ApiError.new(
        'Evolution Go API request failed: POST /user/avatar: Net::ReadTimeout with #<TCPSocket:(closed)>'
      )
    )

    described_class.new(channel: channel, contact: contact, remote_jid: '5511999999999@s.whatsapp.net').perform

    contact.reload
    expect(contact.additional_attributes['evolution_go_avatar_attempted_at']).to be_blank
    expect(contact.additional_attributes['evolution_go_avatar_timeout_at']).to be_present
    expect(contact.avatar).not_to be_attached
    # Short backoff — not enqueueable immediately (unlike previous no-cooldown behavior)
    expect(described_class.should_enqueue?(contact: contact)).to be(false)
  end

  it 'allows enqueue again after avatar timeout cooldown' do
    contact.update!(
      additional_attributes: {
        'evolution_go_enriched_at' => 1.hour.ago.utc.iso8601(3),
        'evolution_go_avatar_timeout_at' => 31.minutes.ago.utc.iso8601(3)
      }
    )

    expect(described_class.should_enqueue?(contact: contact)).to be(true)
  end

  context 'when Evolution Go classifies the avatar response' do
    let(:api_client) { Custom::Whatsapp::EvolutionGo::ApiClient.new(base_url: 'https://go.example.com', instance_token: 'test') }
    let(:lid) { '279224615219224@lid' }

    def avatar_failure(code, error)
      instance_double(HTTParty::Response, success?: false, code: code, parsed_response: { 'error' => error })
    end

    before do
      contact.update!(identifier: lid)
      allow(api_client).to receive(:user_info).and_return(
        instance_double(HTTParty::Response, success?: true, parsed_response: { 'Users' => { lid => { 'Status' => 'Hello' } } })
      )
      allow(Rails.logger).to receive(:warn).and_call_original
    end

    it 'stops at a privacy denial and respects the cooldown even when the push name changes' do
      contact.update!(name: contact.phone_number)
      avatar = stub_request(:post, 'https://go.example.com/user/avatar')
               .with(body: { number: lid, preview: true })
               .to_return(status: 403, body: { error: 'profile picture unavailable' }.to_json, headers: { 'Content-Type' => 'application/json' })

      job = Custom::Whatsapp::EvolutionGo::ContactEnrichmentJob
      job.perform_now(channel.id, contact.id, remote_jid: lid)
      job.perform_now(channel.id, contact.id, remote_jid: lid, push_name: 'New name')

      expect(avatar).to have_been_requested.once
      expect(contact.reload.name).to eq('New name')
      expect(contact.custom_attributes['whatsapp_status']).to eq('Hello')
      travel 5.hours + 59.minutes do
        expect(described_class.should_enqueue?(contact: contact)).to be(false)
      end
      travel 6.hours + 1.second do
        expect(described_class.should_enqueue?(contact: contact)).to be(true)
      end
      expect(Rails.logger).not_to have_received(:warn).with(%r{user/avatar})
    end

    it 'allows manual refresh but keeps the existing photo and stops on the first privacy denial' do
      contact.avatar.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
      contact.update!(additional_attributes: { 'evolution_go_avatar_attempted_at' => Time.current.utc.iso8601(3) })
      expect(api_client).to receive(:user_avatar).with(number: lid, preview: true).once.and_return(avatar_failure(403, 'profile picture unavailable'))

      expect do
        described_class.new(channel: channel, contact: contact, remote_jid: lid, force: true).perform
      end.not_to(change { contact.reload.avatar.blob.id })
    end

    it 'still tries the phone number when the LID has no picture set' do
      url = 'https://cdn.example.com/avatar.jpg'
      expect(api_client).to receive(:user_avatar).with(number: lid, preview: true).ordered.and_return(avatar_failure(404, 'profile picture not set'))
      expect(api_client).to receive(:user_avatar).with(number: '5511999999999', preview: true).ordered.and_return(
        instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'url' => url } })
      )
      expect(Avatar::AvatarFromUrlJob).to receive(:perform_later).with(contact, url)

      described_class.new(channel: channel, contact: contact, remote_jid: lid).perform

      expect(contact.reload.additional_attributes['evolution_go_avatar_attempted_at']).to be_blank
      expect(Rails.logger).not_to have_received(:warn).with(%r{user/avatar})
    end

    it 'keeps unexpected authorization errors visible without logging the provider body' do
      allow(api_client).to receive(:user_avatar).and_return(avatar_failure(403, 'wrong instance key: sensitive'))

      described_class.new(channel: channel, contact: contact, remote_jid: lid).perform

      expect(Rails.logger).to have_received(:warn).with(%r{user/avatar.*HTTP 403}).at_least(:once)
      expect(Rails.logger).not_to have_received(:warn).with(/sensitive/)
    end

    it 'does not try another identifier or start a cooldown after HTTP 429' do
      expect(api_client).to receive(:user_avatar).once.and_return(avatar_failure(429, 'WhatsApp rate limit'))

      described_class.new(channel: channel, contact: contact, remote_jid: lid).perform

      expect(contact.reload.additional_attributes['evolution_go_avatar_attempted_at']).to be_blank
      expect(contact.additional_attributes['evolution_go_enriched_at']).to be_blank
    end
  end

  it 'queries /user/avatar with LID before phone digits' do
    contact.update!(
      identifier: '279224615219224@lid',
      additional_attributes: { 'evolution_go_remote_jid' => '5511999999999@s.whatsapp.net' }
    )
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    expect(api_client).to receive(:user_avatar).with(number: '279224615219224@lid', preview: true).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: { 'data' => { 'url' => 'https://cdn.example.com/lid-avatar.jpg' } }
      )
    )
    expect(Avatar::AvatarFromUrlJob).to receive(:perform_now).with(contact, 'https://cdn.example.com/lid-avatar.jpg')

    described_class.new(channel: channel, contact: contact, force: true).perform
  end

  it 'falls back to PN jid when LID avatar times out' do
    contact.update!(identifier: '279224615219224@lid')
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    allow(Kernel).to receive(:sleep)
    allow(api_client).to receive(:user_avatar).with(number: '279224615219224@lid', preview: true).and_raise(
      Custom::Whatsapp::EvolutionGo::ApiError.new(
        'Evolution Go API request failed: POST /user/avatar: Net::ReadTimeout'
      )
    )
    expect(api_client).to receive(:user_avatar)
      .with(number: '5511999999999@s.whatsapp.net', preview: true)
      .and_return(
        instance_double(
          HTTParty::Response,
          success?: true,
          parsed_response: { 'data' => { 'url' => 'https://cdn.example.com/pn-avatar.jpg' } }
        )
      )
    expect(Avatar::AvatarFromUrlJob).to receive(:perform_now).with(contact, 'https://cdn.example.com/pn-avatar.jpg')

    described_class.new(
      channel: channel,
      contact: contact,
      remote_jid: '5511999999999@s.whatsapp.net',
      force: true
    ).perform
  end

  it 'does not stamp 6h cooldown when LID returns empty and PN times out' do
    contact.update!(identifier: '279224615219224@lid')
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    allow(api_client).to receive(:user_avatar).with(number: '279224615219224@lid', preview: true).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => {} })
    )
    allow(api_client).to receive(:user_avatar).with(number: '5511999999999@s.whatsapp.net', preview: true).and_raise(
      Custom::Whatsapp::EvolutionGo::ApiError.new(
        'Evolution Go API request failed: POST /user/avatar: Net::ReadTimeout'
      )
    )

    described_class.new(
      channel: channel,
      contact: contact,
      remote_jid: '5511999999999@s.whatsapp.net'
    ).perform

    contact.reload
    expect(contact.additional_attributes['evolution_go_avatar_attempted_at']).to be_blank
    expect(contact.additional_attributes['evolution_go_avatar_timeout_at']).to be_present
  end

  it 'allows enqueue again after avatar attempt cooldown' do
    contact.update!(
      additional_attributes: {
        'evolution_go_enriched_at' => 1.hour.ago.utc.iso8601(3),
        'evolution_go_avatar_attempted_at' => 7.hours.ago.utc.iso8601(3)
      }
    )

    expect(described_class.should_enqueue?(contact: contact)).to be(true)
  end

  it 'always enqueues when force is true even after a recent avatar attempt' do
    contact.update!(
      additional_attributes: {
        'evolution_go_enriched_at' => Time.current.utc.iso8601(3),
        'evolution_go_avatar_attempted_at' => Time.current.utc.iso8601(3)
      }
    )

    expect(described_class.should_enqueue?(contact: contact, force: true)).to be(true)
  end

  it 'does not stamp an empty evolution_go_remote_jid when the profile has no LID or Devices' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).with(numbers: ['5511999999999']).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: {
          'data' => {
            'Users' => {
              '5511999999999@s.whatsapp.net' => {
                'Status' => 'Available'
              }
            }
          },
          'message' => 'success'
        }
      )
    )
    allow(api_client).to receive(:user_avatar).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => {} })
    )

    described_class.new(channel: channel, contact: contact, force: true).perform

    contact.reload
    expect(contact.custom_attributes['whatsapp_status']).to eq('Available')
    expect(contact.additional_attributes).not_to have_key('evolution_go_remote_jid')
  end

  it 'queries /user/info with digits only and applies status/LID from filled Users payload' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).with(numbers: ['5511999999999']).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: {
          'data' => {
            'Users' => {
              '5511999999999@s.whatsapp.net' => {
                'Status' => 'Available',
                'PictureID' => '1',
                'PictureURL' => 'https://cdn.example.com/from-info.jpg',
                'LID' => '123456789012345@lid',
                'Devices' => ['5511999999999@s.whatsapp.net']
              }
            }
          },
          'message' => 'success'
        }
      )
    )
    allow(api_client).to receive(:user_avatar).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: { 'data' => { 'url' => 'https://cdn.example.com/avatar.jpg' } }
      )
    )
    allow(Avatar::AvatarFromUrlJob).to receive(:perform_now)

    described_class.new(channel: channel, contact: contact, force: true).perform

    contact.reload
    expect(contact.custom_attributes['whatsapp_status']).to eq('Available')
    expect(contact.identifier).to eq('123456789012345@lid')
    expect(contact.additional_attributes['evolution_go_remote_jid']).to eq('123456789012345@lid')
  end

  it 'retries /user/info with digits when phone@s.whatsapp.net returns empty Users fields' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).with(numbers: ['5511999999999@s.whatsapp.net']).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: {
          'data' => {
            'Users' => {
              '5511999999999@s.whatsapp.net' => {
                'Status' => '',
                'PictureID' => '',
                'PictureURL' => '',
                'Devices' => []
              }
            }
          },
          'message' => 'success'
        }
      )
    )
    allow(api_client).to receive(:user_info).with(numbers: ['5511999999999']).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: {
          'data' => {
            'Users' => {
              '5511999999999@s.whatsapp.net' => {
                'Status' => 'Hello',
                'LID' => '999@lid',
                'Devices' => ['5511999999999@s.whatsapp.net']
              }
            }
          },
          'message' => 'success'
        }
      )
    )
    allow(api_client).to receive(:user_avatar).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => {} })
    )

    described_class.new(
      channel: channel,
      contact: contact,
      remote_jid: '5511999999999@s.whatsapp.net',
      force: true
    ).perform

    expect(contact.reload.custom_attributes['whatsapp_status']).to eq('Hello')
  end

  it 'falls back to PictureURL from /user/info when /user/avatar is privacy-blocked' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: {
          'data' => {
            'Users' => {
              '5511999999999@s.whatsapp.net' => {
                'Status' => 'x',
                'PictureID' => '42',
                'PictureURL' => '',
                'Devices' => ['5511999999999@s.whatsapp.net']
              }
            }
          }
        }
      )
    )
    allow(api_client).to receive(:user_avatar).and_return(
      instance_double(
        HTTParty::Response,
        success?: false,
        code: 500,
        parsed_response: { 'error' => 'the user has hidden their profile picture from you' }
      )
    )
    expect(Avatar::AvatarFromUrlJob).not_to receive(:perform_later)

    described_class.new(channel: channel, contact: contact, force: true).perform
  end

  it 'uses PictureURL from /user/info and skips /user/avatar when URL is present' do
    allow(api_client).to receive(:user_info).and_return(
      instance_double(
        HTTParty::Response,
        success?: true,
        parsed_response: {
          'data' => {
            'Users' => {
              '5511999999999@s.whatsapp.net' => {
                'Status' => 'Hello',
                'PictureID' => '99',
                'PictureURL' => 'https://cdn.example.com/info-pic.jpg',
                'Devices' => ['5511999999999@s.whatsapp.net']
              }
            }
          }
        }
      )
    )
    expect(api_client).not_to receive(:user_check)
    expect(api_client).not_to receive(:user_avatar)
    expect(Avatar::AvatarFromUrlJob).to receive(:perform_now).with(contact, 'https://cdn.example.com/info-pic.jpg')

    described_class.new(channel: channel, contact: contact, force: true).perform

    expect(contact.reload.additional_attributes['evolution_go_picture_id']).to eq('99')
    expect(contact.custom_attributes['whatsapp_status']).to eq('Hello')
  end

  it 'does not mark enriched_at when /user/info is rate-limited' do
    allow(api_client).to receive(:user_info).and_return(
      instance_double(
        HTTParty::Response,
        success?: false,
        code: 500,
        parsed_response: { 'error' => 'failed to send usync query: info query returned status 429: rate-overlimit' }
      )
    )
    expect(api_client).not_to receive(:user_avatar)

    described_class.new(channel: channel, contact: contact, force: true).perform

    expect(contact.reload.additional_attributes['evolution_go_enriched_at']).to be_blank
  end

  it 'does not start avatar cooldown on rate-overlimit from /user/avatar' do
    stub_user_check(exists: true)
    allow(api_client).to receive(:user_info).and_return(
      instance_double(HTTParty::Response, success?: true, parsed_response: { 'data' => { 'Users' => {} } })
    )
    allow(api_client).to receive(:user_avatar).and_return(
      instance_double(
        HTTParty::Response,
        success?: false,
        code: 500,
        parsed_response: { 'error' => 'failed to send usync query: info query returned status 429: rate-overlimit' }
      )
    )

    described_class.new(channel: channel, contact: contact, force: true).perform

    expect(contact.reload.additional_attributes['evolution_go_avatar_attempted_at']).to be_blank
    expect(contact.additional_attributes['evolution_go_enriched_at']).to be_blank
  end

  it 'delegates WhatsApp group contacts to GroupMetadataService' do
    group_jid = '120363012345678901@g.us'
    group_contact = create(
      :contact,
      account: account,
      phone_number: nil,
      identifier: group_jid,
      name: 'Old Name (GROUP)',
      additional_attributes: {
        Custom::Whatsapp::Evolution::GroupKeys::IS_WHATSAPP_GROUP_KEY => true,
        Custom::Whatsapp::Evolution::GroupKeys::EVOLUTION_GROUP_JID_KEY => group_jid
      }
    )
    metadata = instance_double(Custom::Whatsapp::Evolution::GroupMetadataService)
    allow(Custom::Whatsapp::Evolution::GroupMetadataService).to receive(:new)
      .with(channel: channel)
      .and_return(metadata)

    expect(metadata).to receive(:warm_cache!).with(group_jid)
    expect(api_client).not_to receive(:user_info)

    described_class.new(channel: channel, contact: group_contact, force: true).perform
  end
end
