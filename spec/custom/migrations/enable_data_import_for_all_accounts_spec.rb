require 'rails_helper'
require Rails.root.join('db/migrate/20261103142055_enable_data_import_for_all_accounts')

RSpec.describe EnableDataImportForAllAccounts do
  it 'enables data import in both stores without changing fork flags' do
    account = create(:account)
    account.enable_features!('branded_email_templates')
    account.disable_features!('data_import', 'shopify_custom_apps')
    # A legacy bit can disagree with the authoritative JSONB override.
    account.update!(feature_data_import: true)

    described_class.new.up

    account.reload
    expect(account.feature_data_import?).to be true
    expect(account.enabled_features_data['data_import']).to be true
    expect(account.feature_enabled?('data_import')).to be true
    expect(account.feature_enabled?('branded_email_templates')).to be true
    expect(account.feature_enabled?('shopify_custom_apps')).to be false
  end
end
