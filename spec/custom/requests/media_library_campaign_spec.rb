require 'rails_helper'

RSpec.describe 'Media library campaign delivery', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
  end
  let(:label) { create(:label, account: account) }

  before { account.enable_features!(:campaigns, :campaign_analytics) }

  { 'image' => ['spec/assets/sample.png', 'image/png'], 'document' => ['spec/fixtures/files/sample.pdf', 'application/pdf'] }.each do |kind, fixture|
    it "preserves the public #{kind} URL through campaign processing to the mocked Cloud API" do
      post "/api/v1/accounts/#{account.id}/media_library_items",
           params: { file: Rack::Test::UploadedFile.new(Rails.root.join(fixture.first), fixture.last), format_filter: kind.upcase },
           headers: admin.create_new_auth_token
      expect(response).to have_http_status(:created)
      media = response.parsed_body
      channel.update!(message_templates: [{ name: 'media_offer', language: 'en', status: 'APPROVED',
                                            components: [{ type: 'HEADER', format: kind.upcase }, { type: 'BODY', text: 'Offer' }] }])
      contact = create(:contact, :with_phone_number, account: account)
      contact.update_labels([label.title])
      campaign = create(:campaign, inbox: channel.inbox, account: account, audience: [{ type: 'Label', id: label.id }],
                                   template_params: { name: 'media_offer', language: 'en', processed_params: {
                                     header: { media_type: kind, media_url: media['public_url'], media_name: media['filename'] }
                                   } })
      expected_media = { 'link' => media['public_url'] }
      expected_media['filename'] = media['filename'] if kind == 'document'
      request = stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages').with do |req|
        JSON.parse(req.body).dig('template', 'components', 0, 'parameters', 0, kind) == expected_media
      end.to_return(status: 200, body: { messages: [{ id: 'wamid.media-library' }] }.to_json,
                    headers: { 'Content-Type' => 'application/json' })

      expect(request).not_to have_been_requested
      Campaigns::SendWhatsappBatchJob.perform_now(campaign)

      expect(request).to have_been_requested.once
      expect(campaign.campaign_recipients.sole).to have_attributes(status: 'sent', source_id: 'wamid.media-library')
      get URI(media['public_url']).request_uri
      expect(response).to have_http_status(:ok)
    end
  end
end
