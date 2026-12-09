require 'rails_helper'

RSpec.describe Custom::DataImports::Data7::SalesRows do
  it 'returns nil at EOF and skips empty physical lines' do
    reader = described_class.new("\nvalue;other\n\n", ';')
    expect(reader.shift).to eq(%w[value other])
    expect(reader.shift).to be_nil
    expect(reader.shift).to be_nil
  end

  it 'rejects unclosed quotes instead of consuming subsequent lines' do
    reader = described_class.new("value;\"broken\nnext;contact\n", ';')
    expect { reader.shift }.to raise_error(CSV::MalformedCSVError)
  end

  it 'reports the actual physical line after skipped blank lines' do
    reader = described_class.new("first;row\n\nname;\"broken\n", ';')
    reader.shift
    expect { reader.shift }.to raise_error(CSV::MalformedCSVError, /line 3/)
  end
end
