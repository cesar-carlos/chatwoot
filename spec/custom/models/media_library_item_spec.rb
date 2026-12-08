require 'rails_helper'

RSpec.describe MediaLibraryItem do
  let(:account) { create(:account) }

  def build_item(type, size = 10)
    item = described_class.new(account: account)
    item.file.attach(io: StringIO.new('a' * size), filename: 'file', content_type: type, identify: false)
    item
  end

  it 'requires an attached supported nonempty file' do
    expect(described_class.new(account: account)).not_to be_valid
    expect(build_item('text/html')).not_to be_valid
    expect(build_item('image/svg+xml')).not_to be_valid
    expect(build_item('image/png', 0)).not_to be_valid
    expect(build_item('application/pdf')).to be_valid
  end

  it 'enforces image and document size limits' do
    stub_const('MediaLibraryItem::IMAGE_LIMIT', 5)
    stub_const('MediaLibraryItem::DOCUMENT_LIMIT', 15)
    expect(build_item('image/png')).not_to be_valid
    expect(build_item('application/pdf')).to be_valid
    expect(build_item('application/pdf', 16)).not_to be_valid
  end

  it 'does not offer WebP to template campaigns' do
    expect(build_item('image/webp').campaign_format).to be_nil
    expect(build_item('image/jpeg').campaign_format).to eq('IMAGE')
    expect(build_item('application/pdf').campaign_format).to eq('DOCUMENT')
  end

  it 'generates distinct durable opaque public tokens' do
    first = build_item('application/pdf')
    second = build_item('application/pdf')
    first.save!
    second.save!
    expect(first.public_token.length).to eq(32)
    expect(first.reload.public_token).not_to eq(second.public_token)
  end
end
