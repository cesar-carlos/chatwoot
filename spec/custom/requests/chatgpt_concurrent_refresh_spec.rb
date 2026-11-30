require 'rails_helper'

RSpec.describe 'Concurrent personal ChatGPT refresh', type: :request do
  self.use_transactional_tests = false

  it 'serializes refresh across independent ActiveRecord connections' do
    account = create(:account)
    user = create(:user, account: account)
    membership = account.account_users.find_by!(user_id: user.id)
    account.update!(custom_attributes: { 'chatgpt_pilot_user_ids' => [user.id] })
    connection = Custom::ChatgptConnection.create!(account_user: membership, client_id: 'oaiapp_test', credentials: {
      access_token: 'expired', refresh_token: 'old-refresh', expires_at: 0, scope: 'chatgpt.tokens.use.direct'
    }.to_json)
    client = instance_double(Custom::Llm::ChatgptPlan::HttpClient)
    config = instance_double(Custom::Llm::ChatgptPlan::Configuration, ensure_ready!: nil, client_id: 'oaiapp_test')
    allow(client).to receive(:token).and_return(
      'access_token' => 'new-token', 'refresh_token' => 'new-refresh', 'token_type' => 'Bearer', 'expires_in' => 3600
    )
    allow(client).to receive(:models).with('new-token').and_return([])
    threads = Array.new(2) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          member = AccountUser.find(membership.id)
          Custom::ChatgptConnectionService.new(member, client: client, configuration: config).models
        end
      end
    end
    threads.each(&:value)
    expect(client).to have_received(:token).once
    expect(connection.reload.token_set['refresh_token']).to eq('new-refresh')
  ensure
    threads&.each(&:join)
    account&.destroy!
    user&.destroy!
  end
end
