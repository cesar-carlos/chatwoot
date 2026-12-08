require 'rails_helper'

RSpec.describe 'Campaign delivery summaries', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:channel) { create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false) }
  let(:campaign) { create(:campaign, account: account, inbox: channel.inbox, campaign_status: :completed) }

  before { account.enable_features!(:campaigns, :campaign_analytics) }

  def recipient(status, target = campaign)
    CampaignRecipient.create!(campaign: target, account: target.account, inbox: target.inbox,
                              contact: create(:contact, account: target.account), status: status)
  end

  it 'returns mixed results without changing the lifecycle or exposing recipient data' do
    recipient(:failed)
    recipient(:sent)
    get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}", headers: admin.create_new_auth_token

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('campaign_status' => 'completed', 'delivery_summary' => { 'failed' => 1, 'sent' => 1 })
  end

  it 'scopes list summaries to the authorized account' do
    recipient(:failed)
    other = create(:campaign)
    recipient(:failed, other)
    get "/api/v1/accounts/#{account.id}/campaigns", headers: admin.create_new_auth_token

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.size).to eq(1)
    expect(response.parsed_body.first['delivery_summary']).to eq('failed' => 1)
  end

  it 'uses one aggregate query for multiple campaigns' do
    recipient(:failed)
    second = create(:campaign, account: account, inbox: channel.inbox)
    recipient(:sent, second)
    summary = Custom::Campaigns::DeliverySummary.new(account: account, campaign_ids: [campaign.id, second.id])
    queries = []
    subscriber = lambda do |*, payload|
      queries << payload[:sql] if payload[:sql].include?('GROUP BY') && payload[:sql].include?('campaign_recipients')
    end

    ActiveSupport::Notifications.subscribed(subscriber, 'sql.active_record') do
      expect(summary.for_campaign(campaign)).to eq('failed' => 1)
      expect(summary.for_campaign(second)).to eq('sent' => 1)
    end
    expect(queries.size).to eq(1)
  end

  it 'does not expose outcomes when analytics is disabled' do
    recipient(:failed)
    account.disable_features!(:campaign_analytics)
    get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}", headers: admin.create_new_auth_token

    expect(response.parsed_body['delivery_summary']).to be_nil
  end

  it 'does not allow cross-account access' do
    other_admin = create(:user, :administrator)
    get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}", headers: other_admin.create_new_auth_token

    expect(response).to have_http_status(:unauthorized)
  end

  it 'returns empty counts for WhatsApp campaigns without recipients' do
    get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}", headers: admin.create_new_auth_token

    expect(response.parsed_body['delivery_summary']).to eq({})
  end

  it 'does not add WhatsApp outcomes to live chat campaigns' do
    live_chat = create(:campaign, account: account)
    get "/api/v1/accounts/#{account.id}/campaigns/#{live_chat.display_id}", headers: admin.create_new_auth_token

    expect(response.parsed_body['delivery_summary']).to be_nil
  end
end
