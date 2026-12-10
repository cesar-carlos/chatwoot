require 'rails_helper'

RSpec.describe 'Data7 import API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:label) { create(:label, account: account) }
  let(:file) { fixture_file_upload(Rails.public_path.join('downloads/import-data7-sample.csv'), 'text/csv') }
  let(:params) { { source_provider: 'csv', file_format: 'data7', import_types: ['contacts'], import_file: file, contact_label_id: label.id } }

  before { account.enable_features!('data_import') }

  it 'retains the format and label in the job and response' do
    expect do
      post api_v1_account_data_imports_url(account_id: account.id), params: params, headers: admin.create_new_auth_token
    end.to have_enqueued_job(DataImports::Csv::PreparationJob)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['file_format']).to eq('data7')
    expect(account.data_imports.last.source_metadata).to include('file_format' => 'data7', 'contact_label' => include('id' => label.id))
  end

  it 'retains all selected labels for Data7 multipart imports' do
    other = create(:label, account: account)
    selections = params.except(:contact_label_id).merge(contact_label_ids: [label.id, other.id])
    post api_v1_account_data_imports_url(account_id: account.id), params: selections, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['contact_labels'].pluck('id')).to eq([label.id, other.id])
    expect(account.data_imports.last.source_metadata['contact_labels'].pluck('id')).to eq([label.id, other.id])
  end

  [[], {}, 'unknown'].each do |format|
    it "rejects malformed format #{format.inspect}" do
      post api_v1_account_data_imports_url(account_id: account.id), params: params.except(:import_file).merge(file_format: format),
                                                                    headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.data_imports).to be_empty
    end
  end

  it 'does not allow Data7 format on a remote provider' do
    post api_v1_account_data_imports_url(account_id: account.id), params: params.merge(source_provider: 'intercom'),
                                                                  headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.data_imports).to be_empty
  end
end
