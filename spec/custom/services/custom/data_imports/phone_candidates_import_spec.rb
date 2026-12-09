require 'rails_helper'

RSpec.describe Custom::DataImports::PhoneCandidates do
  let(:account) { create(:account) }
  let(:legacy) { '+556698765432' }
  let(:canonical) { '+5566998765432' }

  phone_pairs = [['+556698765432', '+5566998765432'], ['+5566998765432', '+556698765432']].freeze

  %w[csv intercom freshdesk].each do |provider|
    context "with #{provider}" do
      let(:data_import) do
        if provider == 'csv'
          create(:data_import, account: account, source_provider: provider, source_type: 'file', import_types: ['contacts'])
        else
          create(:data_import, provider.to_sym, account: account)
        end
      end

      def import_phone(phone, email: nil)
        if data_import.source_provider == 'csv'
          Contact.transaction do
            DataImports::Csv::ContactWriter.new(account, { 'name' => 'Imported', 'phone_number' => phone, 'email' => email }).perform.first
          end
        else
          importer = DataImports::Importer.new(data_import: data_import)
          importer.send(:import_contact, { 'id' => SecureRandom.uuid, 'name' => 'Imported', 'phone' => phone, 'email' => email })
        end
      end

      phone_pairs.each do |stored, incoming|
        it "reuses #{stored} for #{incoming} and retains its address" do
          contact = create(:contact, account: account, phone_number: stored)
          expect { expect(import_phone(incoming).id).to eq(contact.id) }.not_to change(Contact, :count)
          expect(contact.reload.phone_number).to eq(stored)
        end
      end

      it 'does not match another account' do
        create(:contact, phone_number: legacy)
        expect { import_phone(canonical) }.to change(account.contacts, :count).by(1)
      end

      it 'does not add a ninth digit to landlines' do
        create(:contact, account: account, phone_number: '+556635159875')
        expect { import_phone('+5566935159875') }.to change(account.contacts, :count).by(1)
      end

      it 'does not change foreign phone matching' do
        contact = create(:contact, account: account, phone_number: '+14155552671')
        expect(import_phone('+14155552671').id).to eq(contact.id)
      end

      it 'rejects ambiguous variants without changing contacts' do
        create(:contact, account: account, phone_number: legacy)
        create(:contact, account: account, phone_number: canonical)
        if provider == 'csv'
          expect { import_phone(canonical) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
        else
          expect(import_phone(canonical)).to be_nil
          expect(data_import.items.last).to be_failed
        end
        expect(account.contacts.count).to eq(2)
      end

      it 'rejects a phone variant and email pointing to different contacts' do
        create(:contact, account: account, phone_number: legacy)
        create(:contact, account: account, email: 'other@example.com')
        if provider == 'csv'
          expect { import_phone(canonical, email: 'other@example.com') }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
        else
          expect(import_phone(canonical, email: 'other@example.com')).to be_nil
          expect(data_import.items.last).to be_failed
        end
      end

      it 'reuses a newly imported contact when the spelling changes' do
        first = import_phone(legacy)
        expect { expect(import_phone(canonical).id).to eq(first.id) }.not_to change(Contact, :count)
      end
    end
  end
end
