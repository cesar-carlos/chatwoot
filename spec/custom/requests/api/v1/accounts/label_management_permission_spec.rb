require 'rails_helper'

RSpec.describe 'Delegated label catalog management', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/labels" }

  it 'retains administrator-only writes for regular agents' do
    post url, params: { label: { title: 'classified' } }, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
  end

  it 'allows explicitly delegated create, rename and delete in the same account' do
    role = create(:custom_role, account: account, permissions: ['label_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    post url, params: { label: { title: 'classified' } }, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    id = response.parsed_body['id']
    patch "#{url}/#{id}", params: { label: { title: 'renamed' } }, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    delete "#{url}/#{id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
  end

  it 'does not grant export, import or contact deletion' do
    role = create(:custom_role, account: account, permissions: ['label_manage'])
    membership = account.account_users.find_by!(user: agent)
    membership.update!(custom_role: role)
    policy = ContactPolicy.new({ user: agent, account: account, account_user: membership }, Contact)
    expect(policy.export?).to be(false)
    expect(policy.import?).to be(false)
    expect(policy.destroy?).to be(false)
  end
end
