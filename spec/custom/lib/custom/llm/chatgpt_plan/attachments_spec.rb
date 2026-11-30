require 'rails_helper'

RSpec.describe Custom::Llm::ChatgptPlan::Attachments do
  let(:service) { instance_double(Custom::ChatgptConnectionService, ensure_capability!: nil) }
  let(:blob) { instance_double(ActiveStorage::Blob, content_type: 'image/png', byte_size: 3, filename: 'image.png') }
  let(:attachment) { instance_double(Attachment, file_blob: blob, file: instance_double(ActiveStorage::Attached::One, attached?: true)) }

  it 'encodes storage bytes without fetching a user-provided URL' do
    allow(blob).to receive(:download).and_yield('abc')
    expect(described_class.part(attachment, service)).to eq(type: 'input_image', image_url: 'data:image/png;base64,YWJj')
    expect(service).to have_received(:ensure_capability!).with('images')
  end

  it 'rejects oversized attachments before downloading them' do
    allow(blob).to receive(:byte_size).and_return(described_class::MAX_BYTES + 1)
    expect(blob).not_to receive(:download)
    expect { described_class.part(attachment, service) }.to raise_error(Custom::Llm::ChatgptPlan::Unavailable)
  end

  it 'excludes unsupported audio instead of sending it as text' do
    allow(blob).to receive(:content_type).and_return('audio/ogg')
    expect(blob).not_to receive(:download)
    expect(described_class.part(attachment, service)).to be_nil
  end

  it 'does not read conversation attachments without explicit consent' do
    allow(service).to receive(:connection).and_return(instance_double(Custom::ChatgptConnection, preferences: {}))
    conversation = instance_double(Conversation)
    expect(conversation).not_to receive(:attachments)
    messages = [{ role: 'user', content: 'Hi' }]
    expect(described_class.append(messages, conversation: conversation, service: service)).to eq(messages)
  end
end
