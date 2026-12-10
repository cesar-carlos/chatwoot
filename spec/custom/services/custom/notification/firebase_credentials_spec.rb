require 'rails_helper'

RSpec.describe Custom::Notification::FirebaseCredentials do
  let(:valid) { { type: 'service_account', project_id: 'test', private_key: 'mock-key', client_email: 'test@example.invalid', token_uri: 'https://oauth2.googleapis.com/token' }.to_json }

  it 'accepts a complete service account document' do
    expect(described_class.validate!(valid)['project_id']).to eq('test')
  end

  ['secret-not-json', 'null', '[]', '"string"', '{}', '{"type":"authorized_user"}'].each do |value|
    it "rejects invalid configuration #{value.inspect} without exposing it" do
      expect { described_class.validate!(value) }.to raise_error(described_class::InvalidConfiguration) { |e| expect(e.cause).to be_nil }
    end
  end

  it 'rejects a missing field' do
    document = JSON.parse(valid).except('private_key')
    expect { described_class.validate!(document.to_json) }.to raise_error(described_class::InvalidConfiguration)
  end
end
