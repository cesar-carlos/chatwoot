require 'rails_helper'

RSpec.describe Custom::InstallationConfig do
  let(:valid) { { type: 'service_account', project_id: 'test', private_key: 'mock-key', client_email: 'test@example.invalid', token_uri: 'https://oauth2.googleapis.com/token' }.to_json }

  it 'rejects malformed settings at save time with a translated validation error' do
    config = InstallationConfig.new(name: 'FIREBASE_CREDENTIALS', value: 'private-malformed-json')
    expect(config).not_to be_valid
    expect(config.errors[:value]).to include(I18n.t('firebase_credentials.invalid'))
    expect(config.errors.full_messages.join).not_to include('private-malformed-json')
  end

  it 'allows clearing the credentials' do
    expect(InstallationConfig.new(name: 'FIREBASE_CREDENTIALS', value: '')).to be_valid
  end

  it 'does not prevent unrelated updates to a legacy invalid setting' do
    config = InstallationConfig.create!(name: 'FIREBASE_CREDENTIALS', value: valid)
    # rubocop:disable Rails/SkipsModelValidations -- reproduce invalid legacy configuration already persisted
    config.update_column(:serialized_value, { value: 'legacy-invalid' }.with_indifferent_access)
    # rubocop:enable Rails/SkipsModelValidations
    expect(config.reload.update(locked: false)).to be true
  end
end
