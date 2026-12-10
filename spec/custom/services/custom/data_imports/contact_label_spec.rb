require 'rails_helper'

RSpec.describe Custom::DataImports::ContactLabel do
  let(:account) { create(:account) }
  let(:label) { create(:label, account: account, title: 'imported') }
  let(:contact) { create(:contact, account: account) }
  let(:data_import) do
    create(:data_import, account: account, import_types: ['contacts'],
                         source_metadata: { contact_label: { id: label.id, title: label.title } })
  end

  it 'validates multiple IDs, deduplicates selections and rejects malformed collections' do
    expect(described_class.validate_params!(account, { contact_label_ids: [label.id, label.id.to_s] }, ['contacts'])).to eq([label])
    [nil, '1', {}, [nil], [true], [[1]], (1..101).to_a].each do |ids|
      expect { described_class.validate_params!(account, { contact_label_ids: ids }, ['contacts']) }.to raise_error(ArgumentError)
    end
    expect do
      described_class.validate_params!(account, { contact_label_ids: [label.id], contact_label_id: label.id }, ['contacts'])
    end.to raise_error(ArgumentError)
  end

  it 'rejects labels from another account' do
    expect { described_class.validate!(account, create(:label).id, ['contacts']) }.to raise_error(ArgumentError)
  end

  it 'rejects selecting a label for conversations only' do
    expect { described_class.validate!(account, label.id, ['conversations']) }.to raise_error(ArgumentError)
  end

  [[], {}, '', -1, 1.1, true].each do |invalid|
    it "rejects malformed selection #{invalid.inspect}" do
      expect { described_class.validate!(account, invalid, ['contacts']) }.to raise_error(ArgumentError)
    end
  end

  it 'does not recreate a deleted label and retains its original title for display' do
    data_import
    label.destroy!
    expect { described_class.new(data_import).with_label { nil } }.to raise_error(described_class::Unavailable)
    expect(described_class.describe(data_import)).to include(original_title: 'imported', deleted: true)
  end

  it 'uses the current title after a rename' do
    data_import
    label.update!(title: 'renamed')
    described_class.new(data_import).with_label { |selected| expect(selected.title).to eq('renamed') }
  end

  %w[csv intercom freshdesk].each do |provider|
    context "with #{provider}" do
      let(:data_import) do
        attributes = { account: account, import_types: ['contacts'],
                       source_metadata: { domain: 'acme.freshdesk.com', contact_label: { id: label.id, title: label.title } } }
        if provider == 'csv'
          create(:data_import, **attributes, source_provider: 'csv', source_type: 'file')
        else
          create(:data_import, provider.to_sym, **attributes)
        end
      end

      def import_contact
        if data_import.csv_import?
          DataImports::Csv::ContactWriter.new(account, { 'name' => 'Imported', 'email' => 'customer@example.com', 'labels' => 'existing' },
                                              data_import: data_import).perform.first
        else
          DataImports::Importer.new(data_import: data_import).send(:import_contact,
                                                                   { 'id' => 'source-1', 'name' => 'Imported', 'email' => 'customer@example.com' })
        end
      end

      before { create(:label, account: account, title: 'existing') }

      it 'classifies new and repeated contacts without callbacks or duplicate associations' do
        data_import
        allow(Rails.configuration.dispatcher).to receive(:dispatch)
        first = import_contact
        expect(import_contact.id).to eq(first.id)
        expect(first.reload.label_list).to include('imported')
        expect(first.taggings.joins(:tag).where(tags: { name: 'imported' }).count).to eq(1)
        expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::CONTACT_CREATED, anything, anything)
        expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::CONTACT_UPDATED, anything, anything)
      end

      it 'retains existing labels on matched contacts' do
        existing = create(:contact, account: account, email: 'customer@example.com')
        existing.add_labels(['existing'])
        expect(import_contact.id).to eq(existing.id)
        expect(existing.reload.label_list).to contain_exactly('existing', 'imported')
      end

      it 'adds all selected labels to new and mapped contacts without removing other labels' do
        other = create(:label, account: account, title: 'other')
        data_import.update!(source_metadata: data_import.source_metadata.merge(
          'contact_labels' => [{ 'id' => label.id, 'title' => label.title }, { 'id' => other.id, 'title' => other.title }]
        ))
        imported = import_contact
        imported.add_labels(['existing'])
        expect(import_contact.id).to eq(imported.id)
        expect(imported.reload.label_list).to contain_exactly('existing', 'imported', 'other')
        other.destroy!
        expect { import_contact }.to raise_error(Custom::DataImports::ContactLabel::Unavailable)
      end

      unless provider == 'csv'
        it 'classifies a contact mapped by a previous import without changing skip counters' do
          previous = import_contact
          previous.update_labels([])
          next_import = create(:data_import, provider.to_sym, account: account, import_types: ['contacts'],
                                                              source_metadata: data_import.source_metadata)
          result = DataImports::Importer.new(data_import: next_import).send(:import_contact, { 'id' => 'source-1' })
          expect(result.id).to eq(previous.id)
          expect(previous.reload.label_list).to contain_exactly('imported')
          expect(next_import.items.last).to be_skipped
        end
      end

      it 'rolls back contact creation when classification fails' do
        data_import
        allow(Custom::DataImports::SilentLabels).to receive(:apply).and_raise(ActiveRecord::RecordInvalid.new(Contact.new))
        if data_import.csv_import?
          expect { import_contact }.to raise_error(ActiveRecord::RecordInvalid)
        else
          expect(import_contact).to be_nil
          expect(data_import.items.last).to be_failed
        end
        expect(account.contacts.count).to eq(0)
      end

      it 'fails before writing contacts when the selected label is deleted' do
        data_import
        label.destroy!
        expect { import_contact }.to raise_error(Custom::DataImports::ContactLabel::Unavailable)
        expect(account.contacts.count).to eq(0)
      end
    end
  end
end
