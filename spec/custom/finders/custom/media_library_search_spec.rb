require 'rails_helper'

RSpec.describe Custom::MediaLibrarySearch do
  it 'scopes counts and compatible files before pagination' do
    account = create(:account)
    other = create(:account)
    [account, other].each do |owner|
      item = owner.media_library_items.new
      item.file.attach(io: StringIO.new('%PDF-1.4'), filename: 'Offer 50%.pdf', content_type: 'application/pdf', identify: false)
      item.save!
    end
    scope = described_class.new(account, query: '50%', format_filter: 'DOCUMENT').scope
    expect(scope.count).to eq(1)
    expect(scope.first.account_id).to eq(account.id)
    expect(described_class.new(account, format_filter: 'IMAGE').scope).to be_empty
  end
end
