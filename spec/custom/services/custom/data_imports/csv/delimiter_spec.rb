require 'rails_helper'

RSpec.describe Custom::DataImports::Csv::Delimiter do
  formats = [false, true]
  [',', ';', "\t", '|'].each do |separator|
    it "detects #{separator.inspect} using quoted headers instead of customer punctuation" do
      content = CSV.generate_line(%w[name email extra], col_sep: separator, force_quotes: true)
      content += CSV.generate_line(["Jane, |;\t Doe", 'jane@example.com', "Two\nlines"], col_sep: separator)
      io = StringIO.new(content)
      expect(described_class.detect(io)).to eq(separator)
      expect(io.pos).to eq(0)
    end

    formats.each do |data7|
      it "reads #{data7 ? 'Data7' : 'CSV'} with #{separator.inspect} without moving values between contacts" do
        headers = data7 ? %w[NomeCliente Celular Pais EMail Ignored] : %w[name phone_number country email extra]
        name = "Jane, |;\t Doe"
        content = CSV.generate(col_sep: separator, row_sep: "\r\n", force_quotes: true) do |csv|
          csv << headers
          csv << [name, '+5566998765432', 'BR', 'jane@example.com', "Two\nlines"]
          csv << ['Second', '+5566998765433', 'BR', 'second@example.com', 'Ignored']
        end
        content.prepend("\uFEFF")
        attachment = instance_double(ActiveStorage::Blob)
        allow(attachment).to receive(:open).and_yield(StringIO.new(content))
        reader = data7 ? Custom::DataImports::Data7::Reader : DataImports::Csv::Reader
        rows = reader.new(attachment).each.to_a.map(&:first)
        expect(rows.size).to eq(2)
        expect(rows.first.values).to include(name, '+5566998765432', 'jane@example.com')
        expect(rows.last.values).to include('Second', '+5566998765433', 'second@example.com')
        expect(rows.first.keys).to eq(Custom::DataImports::Data7::Reader::HEADERS) if data7
      end
    end
  end

  it 'keeps single-column CSV files valid' do
    expect(described_class.detect(StringIO.new("name\nJane\n"))).to eq(',')
  end

  it 'rejects ambiguous headers instead of selecting the wrong mapping' do
    expect { described_class.detect(StringIO.new("name,email;phone_number\nJane,a;b\n")) }
      .to raise_error(CustomExceptions::DataImport::InvalidCsvError, /Ambiguous/)
  end

  it 'uses the first nonempty logical record and honors quoted separators in extra headers' do
    expect(described_class.detect(StringIO.new("\nname|email|\"extra;,value\"\nJane|a@b.com|x\n"))).to eq('|')
  end
end
