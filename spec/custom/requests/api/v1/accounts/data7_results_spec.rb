require 'rails_helper'

RSpec.describe 'Data7 row results API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:data_import) do
    create(:data_import, account: account, data_type: 'contacts', source_provider: 'csv', source_metadata: { file_format: 'data7' })
  end
  let(:path) { "/api/v1/accounts/#{account.id}/data_imports/#{data_import.id}/row_results" }

  it 'provides paginated JSON and CSV only to authorized account members' do
    get path, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('rows' => [], 'total' => 0, 'page' => 1)
    get "#{path}.csv", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('text/csv')
    get path, headers: create(:user).create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not expose another account import or a generic CSV import' do
    foreign = create(:data_import)
    get path.sub("/#{data_import.id}/row_results", "/#{foreign.id}/row_results"), headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
    data_import.update!(source_metadata: {})
    get path, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects invalid filters at the request boundary' do
    get path, params: { result: 'unknown', page: '1' }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'denies agents without import permissions and expired artifacts' do
    agent = create(:user, account: account, role: :agent)
    get path, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
    data_import.update!(source_metadata: data_import.source_metadata.merge('artifacts_expired_at' => Time.current.iso8601))
    get path, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:gone)
  end

  it 'rejects array parameters instead of silently ignoring them' do
    get path, params: { page: ['1'] }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end
end
