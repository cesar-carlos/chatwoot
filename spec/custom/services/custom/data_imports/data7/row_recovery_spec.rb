require 'rails_helper'

RSpec.describe Custom::DataImports::Data7::RowRecovery do
  let(:headers) { described_class::EXPORT_HEADERS }
  let(:values) do
    row = Array.new(41, '')
    described_class::NUMERIC_PREFIX.each { |index| row[index] = '1' }
    { 13 => 'Example', 14 => 'S', 15 => 'F', 16 => 'C', 18 => '66998765432', 19 => 'first@example.com',
      20 => '5107909', 21 => 'Example City', 23 => 'MT', 24 => 'BR' }.each { |index, value| row[index] = value }
    row
  end

  def read_rows(rows, column_names = headers)
    content = "#{column_names.join(';')}\r\n#{rows.map { |row| row.join(';') }.join("\n")}"
    attachment = instance_double(ActiveStorage::Blob)
    allow(attachment).to receive(:open).and_yield(StringIO.new(content))
    Custom::DataImports::Data7::Reader.new(attachment).each.to_a
  end

  [1, 2].each do |extra|
    it "recovers #{extra} extra email columns without moving the name or phone" do
      broken = values.dup.insert(20, Array.new(extra, 'next@example.com'))
      row = read_rows([broken]).first
      expect(row.first).to eq('NomeCliente' => 'Example', 'Celular' => '66998765432', 'Pais' => 'BR', 'EMail' => 'first@example.com')
      expect(row.last).to eq(['email_columns_recovered'])
    end
  end

  it 'preserves safe recovery with the Email header alias' do
    names = headers.map { |header| header == 'EMail' ? 'Email' : header }
    row = read_rows([values.dup.insert(20, 'next@example.com')], names).first
    expect(row.first).to include('NomeCliente' => 'Example', 'Celular' => '66998765432', 'EMail' => 'first@example.com')
    expect(row.last).to eq(['email_columns_recovered'])
  end

  it 'joins only a verified email continuation and preserves the following contact' do
    next_contact = values.dup
    next_contact[13] = 'Next'
    rows = read_rows([values.first(20) + [''], ['next@example.com'] + values.drop(20), next_contact])
    expect(rows.map { |row| row.first['NomeCliente'] }).to eq(%w[Example Next])
    expect(rows.map(&:last)).to eq([['email_line_break_recovered'], []])
  end

  it 'ignores extra suffix fields without importing them' do
    row = read_rows([values.dup.insert(28, 'Ignored product')]).first
    expect(row.first.keys).to eq(%w[NomeCliente Celular Pais EMail])
    expect(row.first['Pais']).to eq('BR')
    expect(row.last).to eq(['ignored_suffix_columns'])
  end

  it 'rejects an extra column before the name instead of shifting identity' do
    expect { read_rows([values.dup.insert(13, 'Wrong person')]) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
  end

  it 'rejects a following contact instead of treating it as continuation' do
    expect { read_rows([values.first(20) + [''], values]) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
  end

  it 'does not enable recovery for an unrecognized or reordered layout' do
    changed = headers.dup
    changed[0] = 'UnknownColumn'
    expect { read_rows([values.dup.insert(20, 'next@example.com')], changed) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
  end

  it 'rejects a non-email inserted into the email region' do
    expect { read_rows([values.dup.insert(20, 'not an email')]) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
  end

  it 'ignores literal quotes in product descriptions, but rejects them in contact fields' do
    quoted_product = values.dup
    quoted_product[27] = 'Product 1"'
    expect(read_rows([quoted_product]).first.first['NomeCliente']).to eq('Example')
    quoted_name = values.dup
    quoted_name[13] = 'Name"ambiguous'
    expect { read_rows([quoted_name]) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
  end

  it 'rejects a short ordinary row instead of silently padding missing columns' do
    expect { read_rows([values.first(19)]) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
  end

  it 'preserves correctly escaped quotes in contact names' do
    escaped = values.dup
    escaped[13] = '"Example ""quoted"" name"'
    expect(read_rows([escaped]).first.first['NomeCliente']).to eq('Example "quoted" name')
  end

  it 'rejects a quoted product spanning another complete contact record before staging' do
    swallowed = values.dup
    swallowed[27] = "\"Product\n#{values.join(';')}\nEnd\""
    expect { read_rows([swallowed]) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
  end
end
