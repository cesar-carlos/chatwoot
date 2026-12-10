require 'rails_helper'

RSpec.describe Custom::DataImports::Data7::Results do
  let(:data_import) { create(:data_import, source_provider: 'csv', source_metadata: { file_format: 'data7' }) }

  def item(number, **attributes)
    data_import.items.create!({ source_provider: 'csv', source_object_type: 'contact', source_object_id: "row:#{number}",
                                metadata: { row_number: number, fields: { name: '=formula', phone_number: '+5566998765432' },
                                            warnings: [] } }.merge(attributes))
  end

  it 'paginates in source insertion order and excludes another import' do
    51.times { |index| item(index + 1) }
    other = create(:data_import)
    other.items.create!(source_provider: 'csv', source_object_type: 'contact', source_object_id: 'row:1')
    report = described_class.new(data_import, page: '2').page
    expect(report).to include(total: 51, page: 2, per_page: 50)
    expect(report[:rows].pluck('row_number')).to eq([51])
  end

  it 'filters warnings and unprocessed ranges and escapes spreadsheet formulas' do
    item(1, status: :imported)
    item(2, status: :failed, metadata: { row_number: 2, line_start: 3, line_end: 8, unprocessed: true, warnings: [] })
    item(3, metadata: { row_number: 3, warnings: ['email_discarded'] })
    expect(described_class.new(data_import, result: 'warnings').page[:total]).to eq(1)
    report = described_class.new(data_import, result: 'unprocessed').page
    expect(report[:rows].first).to include('status' => 'unprocessed', 'line_end' => 8)
    csv = CSV.parse(described_class.new(data_import, result: 'imported').csv, headers: true)
    expect(csv.first['name']).to eq("'=formula")
    expect(csv.first['phone']).to eq("'+5566998765432")
  end

  it 'rejects malformed pagination and filters' do
    [{ page: '0' }, { page: [] }, { page: '1; DROP' }, { result: [] }, { result: 'unknown' }].each do |params|
      expect { described_class.new(data_import, params) }.to raise_error(ArgumentError)
    end
  end
end
