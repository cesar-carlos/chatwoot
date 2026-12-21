# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Contact do
  let(:contact) { create(:contact) }

  before do
    Rails.root.join('spec/assets/avatar.png').open do |file|
      contact.avatar.attach(io: file, filename: 'avatar.png', content_type: 'image/png')
    end
  end

  it 'serializes an empty thumbnail when another refresh purges the cached attachment and its blob' do
    cached = described_class.find(contact.id)
    expect(cached.avatar).to be_attached

    contact.avatar.purge

    expect(cached.push_event_data[:thumbnail]).to eq('')
    expect(cached.webhook_data).to include(avatar: '', thumbnail: '')
  end

  it 'omits the deleted attachment during the touch callback before the blob is purged' do
    contact.avatar.attachment.delete

    expect(contact.push_event_data[:thumbnail]).to eq('')
  end

  it 'keeps the standard representation for an available avatar' do
    thumbnail = contact.push_event_data[:thumbnail]

    expect(thumbnail).to include('/rails/active_storage/representations/')
    expect(contact.webhook_data).to include(avatar: thumbnail, thumbnail: thumbnail)
  end
end
