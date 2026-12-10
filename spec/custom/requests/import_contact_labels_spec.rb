require 'rails_helper'

RSpec.describe 'Import contact classification', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:label) { create(:label, account: account) }

  before do
    account.enable_features!('data_import')
    allow(DataImports::Source).to receive(:validate_source).and_return({})
  end

  %w[csv intercom freshdesk].each do |provider|
    it "persists and returns the selected label for #{provider}" do
      params = { source_provider: provider, access_token: 'fake-token', domain: 'acme.freshdesk.com',
                 import_types: ['contacts'], contact_label_id: label.id }
      params[:import_file] = Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/contacts.csv'), 'text/csv') if provider == 'csv'
      post api_v1_account_data_imports_url(account_id: account.id), params: params, headers: admin.create_new_auth_token
      expect(response).to have_http_status(:success)
      expect(response.parsed_body.dig('contact_label', 'id')).to eq(label.id)
      expect(account.data_imports.last.source_metadata.dig('contact_label', 'title')).to eq(label.title)
    end

    it "persists multiple labels for #{provider}" do
      other = create(:label, account: account)
      params = { source_provider: provider, access_token: 'fake-token', domain: 'acme.freshdesk.com',
                 import_types: ['contacts'], contact_label_ids: [label.id, other.id] }
      params[:import_file] = Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/contacts.csv'), 'text/csv') if provider == 'csv'
      post api_v1_account_data_imports_url(account_id: account.id), params: params, headers: admin.create_new_auth_token
      expect(response).to have_http_status(:success)
      expect(response.parsed_body['contact_labels'].pluck('id')).to eq([label.id, other.id])
    end
  end

  [nil, '1', { id: 1 }, [true]].each do |selection|
    it "rejects malformed multiple labels #{selection.inspect} before creating an import" do
      post api_v1_account_data_imports_url(account_id: account.id),
           params: { source_provider: 'intercom', access_token: 'fake', contact_label_ids: selection },
           headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.data_imports.count).to eq(0)
    end
  end

  it 'rejects a foreign label in a multi-selection' do
    post api_v1_account_data_imports_url(account_id: account.id),
         params: { source_provider: 'intercom', access_token: 'fake', contact_label_ids: [label.id, create(:label).id] },
         headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.data_imports.count).to eq(0)
  end

  it 'rejects another account label without creating an import' do
    post api_v1_account_data_imports_url(account_id: account.id),
         params: { source_provider: 'intercom', access_token: 'fake', contact_label_id: create(:label).id },
         headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.data_imports.count).to eq(0)
  end

  it 'blocks restarting an import after label deletion' do
    data_import = create(:data_import, :intercom, account: account, status: :failed,
                                                  source_metadata: { contact_label: { id: label.id, title: label.title } })
    label.destroy!
    post "/api/v1/accounts/#{account.id}/data_imports/#{data_import.id}/start", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
    expect(data_import.reload).to be_failed
  end
end
