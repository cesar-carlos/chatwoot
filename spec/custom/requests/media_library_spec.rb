require 'rails_helper'

RSpec.describe 'Media library', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:path) { "/api/v1/accounts/#{account.id}/media_library_items" }

  def upload_pdf
    file = Tempfile.new(['media', '.pdf'])
    file.binmode
    file.write("%PDF-1.4\nTest document\n%%EOF")
    file.rewind
    Rack::Test::UploadedFile.new(file.path, 'application/pdf')
  end

  def create_item(target = account, filename = 'offer.pdf', type = 'application/pdf')
    item = target.media_library_items.new
    item.file.attach(io: StringIO.new("%PDF-1.4\nTest document\n%%EOF"), filename: filename, content_type: type, identify: false)
    item.save!
    item
  end

  it 'uploads persistent media and returns a public URL without exposing storage signed IDs' do
    post path, params: { file: upload_pdf }, headers: headers
    expect(response).to have_http_status(:created)
    payload = response.parsed_body
    expect(payload).to include('content_type' => 'application/pdf', 'campaign_format' => 'DOCUMENT')
    expect(payload['public_url']).to include('/public/media/')
    expect(payload.keys).not_to include('blob_id', 'signed_id')
    item = account.media_library_items.last
    expect(item.file.download).to start_with('%PDF-1.4')
  end

  it 'serves public PDFs without authentication using safe download headers' do
    item = create_item
    expect(item.file.download).to start_with('%PDF')
    get public_media_library_path(token: item.public_token, filename: 'offer.pdf')
    expect(response).to have_http_status(:ok)
    expect(response.body).to start_with('%PDF-1.4')
    expect(response.headers['Content-Disposition']).to start_with('attachment')
    expect(response.headers['Cache-Control']).to eq('no-store')
    expect(response.headers['X-Content-Type-Options']).to eq('nosniff')
  end

  it 'does not trust a forged extension or declared content type' do
    file = Tempfile.new(['malicious', '.png'])
    file.write('<html><script>alert(1)</script></html>')
    file.rewind
    expect do
      post path, params: { file: Rack::Test::UploadedFile.new(file.path, 'image/png') }, headers: headers
    end.not_to change(MediaLibraryItem, :count)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'uses the configured public origin instead of the API request host' do
    create_item
    get path, headers: headers.merge('HTTP_HOST' => 'internal-api.example.org')
    url = response.parsed_body.fetch('items').first.fetch('public_url')
    expect(URI(url).host).to eq('localhost')
    expect(URI(url).port).to eq(3000)
  end

  it 'returns a retryable error without publishing an item when storage upload fails' do
    allow(ActiveStorage::Blob.service).to receive(:upload).and_raise(IOError, 'simulated storage failure')
    expect { post path, params: { file: upload_pdf }, headers: headers }.not_to change(MediaLibraryItem, :count)
    expect(response).to have_http_status(:service_unavailable)
  end

  it 'rejects uploads incompatible with the selected campaign format even if the file chooser is bypassed' do
    ['IMAGE', 'VIDEO', { unexpected: 'DOCUMENT' }].each do |format|
      expect do
        post path, params: { file: upload_pdf, format_filter: format }, headers: headers
      end.not_to change(ActiveStorage::Blob, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end
    post path, params: { file: upload_pdf, format_filter: 'DOCUMENT' }, headers: headers
    expect(response).to have_http_status(:created)
  end

  it 'detects real PNG data and serves it inline through the returned public URL' do
    post path, params: { file: Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/sample.png'), 'application/octet-stream') }, headers: headers
    expect(response).to have_http_status(:created)
    payload = response.parsed_body
    expect(payload).to include('content_type' => 'image/png', 'campaign_format' => 'IMAGE')
    get URI(payload['public_url']).request_uri
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('image/png')
    expect(response.headers['Content-Disposition']).to start_with('inline')
  end

  it 'blocks public access after the owning account is removed' do
    item = create_item
    account.delete
    get public_media_library_path(token: item.public_token, filename: 'offer.pdf')
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects missing, string and signed blob inputs without creating records' do
    [nil, 'signed-blob-id', { id: 'other-account-blob' }].each do |input|
      post path, params: { file: input }, headers: headers
      expect(response).to have_http_status(:unprocessable_entity)
    end
    expect(account.media_library_items.count).to eq(0)
  end

  it 'rejects oversized uploads before creating a blob' do
    stub_const('MediaLibraryItem::DOCUMENT_LIMIT', 5)
    expect { post path, params: { file: upload_pdf }, headers: headers }.not_to change(ActiveStorage::Blob, :count)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'isolates listings and deletion by account and supports escaped search' do
    mine = create_item(account, '50% offer.pdf')
    foreign = create_item(create(:account))
    get path, params: { query: '%' }, headers: headers
    expect(response.parsed_body['items'].pluck('id')).to eq([mine.id])
    expect(response.parsed_body['total']).to eq(1)
    delete "#{path}/#{foreign.id}", headers: headers
    expect(response).to have_http_status(:not_found)
    expect(foreign.reload).to be_persisted
  end

  it 'allows only administrators of the account to list, upload and delete' do
    item = create_item
    [create(:user, account: account, role: :agent), create(:user, :administrator)].each do |user|
      auth = user.create_new_auth_token
      get path, headers: auth
      expect(response).to have_http_status(:unauthorized)
      post path, params: { file: upload_pdf }, headers: auth
      expect(response).to have_http_status(:unauthorized)
      delete "#{path}/#{item.id}", headers: auth
      expect(response).to have_http_status(:unauthorized)
    end
    get path
    expect(response).to have_http_status(:unauthorized)
  end

  it 'revokes the public endpoint immediately on deletion before storage purge runs' do
    item = create_item
    public_path = public_media_library_path(token: item.public_token, filename: 'offer.pdf')
    delete "#{path}/#{item.id}", headers: headers
    expect(response).to have_http_status(:no_content)
    get public_path
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects unknown public tokens and supports byte ranges and HEAD without authentication' do
    item = create_item
    public_path = public_media_library_path(token: item.public_token, filename: 'offer.pdf')
    get public_path, headers: { 'Range' => 'bytes=0-3' }
    expect(response).to have_http_status(:partial_content)
    expect(response.body).to eq('%PDF')
    head public_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to be_empty
    get public_media_library_path(token: 'unknown', filename: 'offer.pdf')
    expect(response).to have_http_status(:not_found)
  end

  it 'filters template-compatible media and bounds pagination' do
    create_item
    create_item(account, 'photo.webp', 'image/webp')
    image = create_item(account, 'photo.png', 'image/png')
    get path, params: { format_filter: 'IMAGE' }, headers: headers
    expect(response.parsed_body['items'].pluck('id')).to eq([image.id])
    get path, params: { format_filter: 'DOCUMENT' }, headers: headers
    expect(response.parsed_body['total']).to eq(1)
    get path, params: { page: 2 }, headers: headers
    expect(response.parsed_body['items']).to eq([])
    [{ page: 0 }, { page: 'abc' }, { format_filter: 'VIDEO' }, { query: ['bad'] }, { page: { value: 1 } }].each do |input|
      get path, params: input, headers: headers
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
