require 'rails_helper'

RSpec.describe 'Contact label operations API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:label) { create(:label, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/contact_label_operations" }
  let(:payload) { { operation: 'add', destination_label_id: label.id, selection: { mode: 'all' } } }

  def prepare
    post url, params: payload, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:accepted)
    record = ContactLabelOperation.last
    Custom::Contacts::PrepareLabelOperationJob.perform_now(record.id)
    record.reload
  end

  it 'allows an agent to prepare and confirm, with idempotent confirmation' do
    create(:contact, :with_email, contact_type: :lead, account: account)
    record = prepare
    expect do
      2.times { post "#{url}/#{record.id}/confirm", headers: agent.create_new_auth_token }
    end.to have_enqueued_job(Custom::Contacts::ExecuteLabelOperationJob).once
    expect(response.parsed_body['status']).to eq('queued')
    expect(response.parsed_body['total']).to eq(1)
  end

  it 'rejects expired reviews without modifying contacts' do
    record = prepare
    record.update!(expires_at: 1.minute.ago)
    expect { post "#{url}/#{record.id}/confirm", headers: agent.create_new_auth_token }.not_to have_enqueued_job
    expect(response.parsed_body['status']).to eq('expired')
  end

  it 'isolates history, access and confirmations between users' do
    record = prepare
    other = create(:user, account: account)
    get url, headers: other.create_new_auth_token
    expect(response.parsed_body).to eq([])
    get "#{url}/#{record.id}", headers: other.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
    post "#{url}/#{record.id}/confirm", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
    get "#{url}/#{record.id}", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
  end

  it 'does not expose another account operation' do
    record = prepare
    foreign = create(:user)
    get "#{url}/#{record.id}", headers: foreign.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires authentication' do
    get url
    expect(response).to have_http_status(:unauthorized)
  end

  it 'resumes a stalled run without resetting completed items' do
    record = prepare
    record.update!(status: 'processing', updated_at: 10.minutes.ago)
    expect { post "#{url}/#{record.id}/resume", headers: agent.create_new_auth_token }
      .to have_enqueued_job(Custom::Contacts::ExecuteLabelOperationJob).with(record.id)
    expect(response).to have_http_status(:ok)
    post "#{url}/#{record.id}/resume", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'rejects missing or foreign labels' do
    post url, params: payload.merge(destination_label_id: create(:label).id), headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(ContactLabelOperation.count).to eq(0)
  end

  [{ operation: [] }, { selection: [] }, { extra: true }, { destination_label_id: [] }, { destination_label_id: '1' }].each do |invalid|
    it "rejects malformed payload #{invalid}" do
      post url, params: payload.merge(invalid), headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(ContactLabelOperation.count).to eq(0)
    end
  end

  it 'reports only eligible contacts in a removal review and its final counts' do
    tagged = create(:contact, :with_email, contact_type: :lead, account: account)
    create(:contact, :with_email, contact_type: :lead, account: account)
    tagged.add_labels([label.title])
    post url, params: { operation: 'remove', source_label_id: label.id, selection: { mode: 'all' } },
              headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:accepted)
    record = ContactLabelOperation.last
    Custom::Contacts::PrepareLabelOperationJob.perform_now(record.id)
    get "#{url}/#{record.id}", headers: agent.create_new_auth_token
    expect(response.parsed_body).to include('total' => 1, 'expected_changes' => 1, 'counts' => { 'pending' => 1 })
    post "#{url}/#{record.id}/confirm", headers: agent.create_new_auth_token
    Custom::Contacts::ExecuteLabelOperationJob.perform_now(record.id)
    get "#{url}/#{record.id}", headers: agent.create_new_auth_token
    expect(response.parsed_body).to include('status' => 'completed', 'total' => 1, 'counts' => { 'changed' => 1 })
    expect(tagged.reload.label_list).to be_empty
  end
end
