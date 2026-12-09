require 'rails_helper'

RSpec.describe Custom::Contacts::SilentLabelChange do
  let(:contact) { create(:contact) }

  def change(operation, source: nil, destination: nil)
    described_class.new(contact: contact, operation: operation, source: source, destination: destination).perform
  end

  it 'adds without replacing existing labels and is idempotent' do
    contact.add_labels(['existing'])
    expect(change('add', destination: 'new')).to eq(:changed)
    expect(change('add', destination: 'new')).to eq(:unchanged)
    expect(contact.reload.label_list).to match_array(%w[existing new])
  end

  it 'removes only the requested association' do
    contact.add_labels(%w[existing keep])
    expect(change('remove', source: 'existing')).to eq(:changed)
    expect(contact.reload.label_list).to eq(['keep'])
  end

  it 'does not add a replacement when the source is absent' do
    expect(change('replace', source: 'missing', destination: 'new')).to eq(:unchanged)
    expect(contact.reload.label_list).to be_empty
  end

  it 'replaces atomically while preserving an existing destination' do
    contact.add_labels(%w[old new keep])
    expect(change('replace', source: 'old', destination: 'new')).to eq(:changed)
    expect(contact.reload.label_list).to match_array(%w[new keep])
  end

  it 'does not dispatch contact events' do
    contact
    expect(Rails.configuration.dispatcher).not_to receive(:dispatch)
    change('add', destination: 'new')
    change('replace', source: 'new', destination: 'other')
    change('remove', source: 'other')
  end

  it 'rejects an identical source and destination' do
    expect { change('replace', source: 'same', destination: 'same') }.to raise_error(ArgumentError)
  end
end
