require 'rails_helper'

RSpec.describe 'Installed dashboard version', type: :request do
  it 'exposes only the current PWA version without authentication or caching' do
    get '/pwa-version'

    expect(response).to have_http_status(:ok)
    expect(response.headers['Cache-Control']).to include('no-store')
    expect(response.parsed_body).to eq('version' => Rails.root.join('custom/PWA_VERSION').read.strip)
    expect(response.parsed_body['version']).to match(/\A\d+\.\d+\.\d+\z/)
  end
end
