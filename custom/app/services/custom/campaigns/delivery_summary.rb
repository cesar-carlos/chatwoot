class Custom::Campaigns::DeliverySummary
  def initialize(account:, campaign_ids:)
    @account = account
    @campaign_ids = campaign_ids
  end

  def for_campaign(campaign)
    return unless @account.feature_enabled?(:campaigns) && @account.feature_enabled?(:campaign_analytics)
    return unless campaign.one_off? && campaign.inbox.inbox_type == 'Whatsapp' && campaign.respond_to?(:campaign_recipients)

    counts.fetch(campaign.id, {})
  end

  private

  def counts
    @counts ||= CampaignRecipient.where(account_id: @account.id, campaign_id: @campaign_ids)
                                 .group(:campaign_id, :status).count.each_with_object({}) do |((campaign_id, status), count), result|
      (result[campaign_id] ||= {})[status] = count
    end
  end
end
