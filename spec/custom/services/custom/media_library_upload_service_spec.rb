require 'rails_helper'

RSpec.describe Custom::MediaLibraryUploadService do
  let(:account) { create(:account) }
  let(:upload) { Rack::Test::UploadedFile.new(Rails.root.join('spec/fixtures/files/sample.pdf'), 'application/pdf') }
  let(:service) { described_class.new(account: account, upload: upload, content_type: 'application/pdf') }

  it 'uploads before publishing and does not upload again after attachment' do
    storage = ActiveStorage::Blob.service
    allow(storage).to receive(:upload).and_wrap_original do |original, *args, **kwargs|
      expect(account.media_library_items).to be_empty
      original.call(*args, **kwargs)
    end
    item = service.perform
    expect(item.file.download).to eq(File.binread(upload.path))
    expect(storage).to have_received(:upload).once
  end

  it 'queues cleanup of a partially uploaded blob and leaves no public record on storage failure' do
    allow(ActiveStorage::Blob.service).to receive(:upload).and_raise(IOError, 'simulated failure')
    expect { service.perform }.to raise_error(ActiveStorage::Error)
    expect(account.media_library_items).to be_empty
    blob = ActiveStorage::Blob.last
    expect(blob.attachments).to be_empty
    expect(ActiveStorage::PurgeJob).to have_been_enqueued.with(blob)
  end

  it 'cleans up the uploaded blob if the library record cannot be saved' do
    allow(account.media_library_items).to receive(:new).and_raise(ActiveRecord::RecordInvalid)
    expect { service.perform }.to raise_error(ActiveRecord::RecordInvalid)
    expect(ActiveStorage::PurgeJob).to have_been_enqueued.with(ActiveStorage::Blob.last)
    expect(account.media_library_items).to be_empty
  end
end
