require 'rails_helper'

RSpec.describe Custom::Notification::FcmService do
  it 'rejects invalid credentials before cache cooldown and never requests a token' do
    allow(Google::Auth::ServiceAccountCredentials).to receive(:make_creds)
    2.times do
      expect do
        Notification::FcmService.new('test', 'malformed-secret').fcm_client
      end.to raise_error(Custom::Notification::FirebaseCredentials::InvalidConfiguration)
    end
    expect(Google::Auth::ServiceAccountCredentials).not_to have_received(:make_creds)
  end
end
