require 'rails_helper'

RSpec.describe Custom::DataImports::Data7::Preparation do
  let(:account) { create(:account) }
  let(:label) { create(:label, account: account, title: 'data7') }
  let(:data_import) do
    create(:data_import, source_provider: 'csv', source_type: 'file', account: account, import_types: ['contacts'],
                         source_metadata: { active_import_run_id: SecureRandom.uuid, file_format: 'data7',
                                            contact_label: { id: label.id, title: label.title } })
  end

  def prepare(content)
    data_import.import_file.attach(io: StringIO.new(content), filename: 'data7.csv', content_type: 'text/csv')
    DataImports::Csv::PreparationJob.perform_now(data_import, data_import.active_import_run_id)
    data_import.reload
  end

  def finish
    importer = DataImports::Csv::Importer.new(data_import: data_import)
    importer.import_contacts_page until importer.contacts_completed?
    importer.finish!
    data_import.reload
  end

  %w[NomeCliente Celular Pais EMail].each do |missing|
    it "requires the #{missing} header before staging anything" do
      headers = %w[NomeCliente Celular Pais EMail] - [missing]
      prepare("#{headers.join(';')}\n#{Array.new(headers.size, 'Example').join(';')}\n")
      expect(data_import).to be_failed
      expect(data_import.items).to be_empty
      expect(account.contacts).to be_empty
    end
  end

  [',', ';', "\t", '|'].each do |separator|
    it "imports and labels Data7 contacts with #{separator.inspect}" do
      content = CSV.generate(col_sep: separator) do |csv|
        csv << %w[NomeCliente Celular Pais EMail]
        csv << ['Example', '66998765432', 'BR', 'example@example.com']
      end
      prepare(content)
      finish
      expect(data_import).to be_completed
      expect(account.contacts.first).to have_attributes(name: 'Example', phone_number: '+5566998765432', email: 'example@example.com')
      expect(account.contacts.first.label_list).to include('data7')
    end

    it "accepts Email with #{separator.inspect}" do
      content = CSV.generate(col_sep: separator) do |csv|
        csv << %w[Ignored Email Pais Celular NomeCliente]
        csv << ['discard', 'example@example.com', 'BR', '6698765432', 'Example']
      end
      prepare(content)
      finish
      expect(data_import).to be_completed
      expect(account.contacts.first).to have_attributes(name: 'Example', email: 'example@example.com', phone_number: '+5566998765432')
      expect(account.contacts.first.label_list).to include('data7')
    end
  end

  it 'imports valid Email rows while rejecting inconsistent widths' do
    prepare("NomeCliente;Celular;Pais;Email;\nValid;66998765432;BR;one@example.com;\nInvalid;66998765432;BR;one@example.com;two@example.com;\n")
    finish
    expect(data_import).to be_completed_with_errors
    expect(data_import.stats['contacts']).to include('total' => 2, 'created' => 1, 'failed' => 1)
    expect(account.contacts.pluck(:name)).to eq(['Valid'])
  end

  it 'rejects both email spellings before staging or changing contacts' do
    prepare("NomeCliente;Celular;Pais;Email;EMail\nExample;66998765432;BR;one@example.com;two@example.com\n")
    expect(data_import).to be_failed
    expect(data_import.items).to be_empty
    expect(account.contacts).to be_empty
  end

  it 'accepts reordered columns and BOM while suppressing contact callbacks' do
    data_import
    allow(Rails.configuration.dispatcher).to receive(:dispatch)
    prepare("\uFEFFEMail;Pais;Celular;NomeCliente\n;BR;66998765432;Example\n")
    finish
    expect(data_import).to be_completed
    expect(account.contacts.first.name).to eq('Example')
    expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::CONTACT_CREATED, anything, anything)
    expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::CONTACT_UPDATED, anything, anything)
  end

  it 'rejects only rows with inconsistent widths and imports subsequent contacts' do
    prepare("NomeCliente;Celular;Pais;EMail
First;66998765432;BR;
Broken;extra;values;here;unexpected
Last;11987654321;BR;
")
    finish
    expect(data_import).to be_completed_with_errors
    expect(account.contacts.pluck(:name)).to contain_exactly('First', 'Last')
    expect(data_import.stats['contacts']).to include('total' => 3, 'created' => 2, 'failed' => 1)
    expect(data_import.items.failed.first.metadata['row_number']).to eq(2)
    expect(data_import.failed_records).to be_attached
  end

  it 'imports earlier valid rows and reports the ambiguous suffix without guessing its records' do
    prepare("NomeCliente;Celular;Pais;EMail\nExample;66998765432;BR;\n\"unterminated\nOther;11987654321;BR;")
    finish
    expect(data_import).to be_completed_with_errors
    expect(account.contacts.pluck(:name)).to eq(['Example'])
    expect(data_import.stats['data7_unprocessed']).to eq(1)
    expect(data_import.items.failed.first.metadata).to include('line_start' => 3, 'line_end' => 4, 'unprocessed' => true)
  end

  it 'groups ninth-digit variants, requires name and phone per row, and ignores extra columns' do
    prepare(<<~CSV)
      NomeCliente;Celular;Pais;EMail;ignored;
      First;6698765432;BR;;secret;
      Second;66998765432;BR;first@example.com;;
      ;66998765432;BR;;;
      No phone;;BR;;;
    CSV
    finish
    expect(data_import).to be_completed_with_errors
    expect(account.contacts.count).to eq(1)
    contact = account.contacts.first
    expect(contact).to have_attributes(name: 'First', phone_number: '+5566998765432', email: 'first@example.com')
    expect(contact.label_list).to include('data7')
    expect(data_import.stats['contacts']).to include('total' => 4, 'created' => 1, 'skipped' => 1, 'failed' => 2, 'processed' => 4)
    rows = Custom::DataImports::Data7::Reader.new(data_import.failed_records).each.to_a
    expect(rows.length).to eq(2)
    expect(rows.first.first['NomeCliente']).to eq('')
  end

  it 'preserves existing contact fields and never merges different phones by email' do
    existing = create(:contact, account: account, name: 'Existing', phone_number: '+556698765432', email: 'old@example.com',
                                additional_attributes: { country: 'US', city: 'Original' })
    prepare("NomeCliente,Celular,Pais,EMail\nChanged,66998765432,BR,new@example.com\nOther,11987654321,BR,old@example.com\n")
    finish
    expect(account.contacts.count).to eq(2)
    expect(existing.reload).to have_attributes(name: 'Existing', phone_number: '+556698765432', email: 'old@example.com', country_code: 'US')
    expect(account.contacts.where.not(id: existing.id).first.email).to be_blank
    expect(data_import.stats.dig('data7', 'warnings', 'email_in_use')).to eq(1)
  end

  it 'reimports without creating duplicates or overwriting populated fields' do
    content = "NomeCliente;Celular;Pais;EMail\nExample;6698765432;BR;example@example.com\n"
    prepare(content)
    finish
    existing = account.contacts.first
    existing.update!(name: 'Preserved')
    data_import.update!(status: :pending, cursor: {}, stats: {},
                        source_metadata: data_import.source_metadata.merge('active_import_run_id' => SecureRandom.uuid))
    data_import.items.destroy_all
    prepare(content)
    finish
    expect(account.contacts.count).to eq(1)
    expect(existing.reload.name).to eq('Preserved')
    expect(data_import.stats['contacts']).to include('created' => 0, 'unchanged' => 1)
  end

  it 'does not modify other accounts or merge ambiguous existing phone variants' do
    create(:contact, phone_number: '+5566998765432')
    create(:contact, account: account, phone_number: '+556698765432')
    create(:contact, account: account, phone_number: '+5566998765432')
    prepare("NomeCliente;Celular;Pais;EMail\nExample;66998765432;BR;\n")
    finish
    expect(data_import.stats.dig('contacts', 'failed')).to eq(1)
    expect(account.contacts.count).to eq(2)
  end

  it 'groups across preparation batch boundaries and preserves the first valid email' do
    rows = ['NomeCliente;Celular;Pais;EMail', 'First;66998765432;BR;invalid']
    rows.concat(Array.new(1000, 'Later;6698765432;BR;first@example.com'))
    rows << 'Last;66998765432;BR;second@example.com'
    prepare(rows.join("\n"))
    expect(data_import.items.count).to eq(1002)
    finish
    expect(account.contacts.count).to eq(1)
    expect(account.contacts.first.email).to eq('first@example.com')
    expect(data_import.stats.dig('contacts', 'skipped')).to eq(1001)
  end

  it 'rejects invalid encoding' do
    prepare("NomeCliente;Celular;Pais;EMail\n\xFF".b)
    expect(data_import).to be_failed
    expect(data_import.items).to be_empty
  end

  it 'accepts Email, reports an invalid email as a warning, and keeps valid multiline names' do
    prepare("NomeCliente\tCelular\tPais\tEmail\n\"First\nLast\"\t6698765432\tBR\tbad;email\n")
    finish
    expect(data_import).to be_completed
    expect(account.contacts.first.name).to eq("First\nLast")
    expect(account.contacts.first.email).to be_blank
    expect(data_import.stats.dig('data7', 'warnings', 'email_discarded')).to eq(1)
    expect(data_import.items.first.metadata).to include('line_start' => 2, 'line_end' => 3)
  end

  it 'does not count failed item logs twice and rejects duplicates of a failed principal' do
    create(:contact, account: account, phone_number: '+556698765432')
    create(:contact, account: account, phone_number: '+5566998765432')
    prepare("NomeCliente;Celular;Pais;EMail\nFirst;66998765432;BR;\nSecond;6698765432;BR;\n")
    finish
    expect(data_import.stats.dig('contacts', 'failed')).to eq(2)
    expect(data_import.stats.dig('contacts', 'skipped')).to eq(0)
    expect(data_import.stats.dig('errors', 'count')).to eq(2)
    expect(data_import.items.last.last_error_message).to include('Principal record 1 failed')
    expect(data_import.items.last.chatwoot_record_id).to be_nil
    expect(CSV.parse(data_import.failed_records.download, headers: true).size).to eq(2)
  end

  it 'does not duplicate contacts, errors or group links when finishing twice' do
    prepare("NomeCliente;Celular;Pais;EMail\nFirst;66998765432;BR;\nSecond;6698765432;BR;\nInvalid;;BR;\n")
    finish
    stats = data_import.stats.deep_dup
    errors = data_import.import_errors.count
    finish
    expect(data_import.stats).to eq(stats)
    expect(data_import.import_errors.count).to eq(errors)
    expect(account.contacts.count).to eq(1)
    expect(data_import.items.skipped.first.chatwoot_record_id).to eq(account.contacts.first.id)
  end

  it 'rejects duplicate aliases globally even when earlier rows look valid' do
    prepare("NomeCliente;Celular;Pais;Email;EMail\nFirst;66998765432;BR;;\n")
    expect(data_import).to be_failed
    expect(data_import.items).to be_empty
  end

  it 'enforces the file row limit before staging any records' do
    stub_const('DataImports::Csv::UploadValidator::MAX_ROWS', 1)
    prepare("NomeCliente;Celular;Pais;EMail\nFirst;66998765432;BR;\nSecond;11987654321;BR;\n")
    expect(data_import).to be_failed
    expect(data_import.items).to be_empty
  end

  it 'rejects an oversized field without losing the following valid record' do
    stub_const('DataImports::Csv::UploadValidator::MAX_FIELD_SIZE', 32)
    prepare("NomeCliente;Celular;Pais;EMail\n#{'A' * 33};66998765432;BR;\nValid;11987654321;BR;\n")
    finish
    expect(account.contacts.pluck(:name)).to eq(['Valid'])
    expect(data_import.items.failed.first.metadata['line_start']).to eq(2)
  end

  it 'keeps failed duplicates grouped when a crashed import is resumed' do
    create(:contact, account: account, phone_number: '+556698765432')
    extra = create(:contact, account: account, phone_number: '+5566998765432')
    prepare("NomeCliente;Celular;Pais;EMail\nFirst;66998765432;BR;\nSecond;6698765432;BR;\n")
    finish
    extra.destroy!
    data_import.update!(status: :failed)
    expect(DataImports::RestartService.new(account: account, data_import: data_import).perform).to eq(:enqueue)
    DataImports::Csv::Importer.new(data_import: data_import).start!
    finish
    expect(data_import.stats['contacts']).to include('imported' => 1, 'skipped' => 1, 'failed' => 0)
    expect(account.contacts.count).to eq(1)
  end
end
