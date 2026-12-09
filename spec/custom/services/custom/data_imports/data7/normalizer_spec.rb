require 'rails_helper'

RSpec.describe Custom::DataImports::Data7::Normalizer do
  def normalize(phone, **options)
    described_class.call({ 'NomeCliente' => 'Example', 'Celular' => phone, 'Pais' => 'BR', 'EMail' => '' }.merge(options.stringify_keys))
  end

  it 'normalizes Brazilian mobile variants while preserving landlines' do
    expect(normalize('66 9876-5432').last).to eq([])
    expect(normalize('66 9876-5432').first['phone_number']).to eq('+5566998765432')
    expect(normalize('66 99876-5432').first['phone_number']).to eq('+5566998765432')
    expect(normalize('11 3456-7890').first['phone_number']).to eq('+551134567890')
  end

  it 'uses valid non-Brazilian country codes for national numbers' do
    fields, warnings = normalize('030901820', Pais: 'DE')
    expect(fields['phone_number']).to eq('+4930901820')
    expect(fields['country']).to eq('DE')
    expect(warnings).to eq([])
  end

  it 'defaults invalid country, discards invalid email, and honors international codes' do
    fields, warnings = normalize('+14155552671', Pais: 'MT-invalid', EMail: 'invalid')
    expect(fields['phone_number']).to eq('+14155552671')
    expect(warnings).to contain_exactly('country_defaulted', 'email_discarded')
  end

  ['', '98765432', '66998765432/11987654321', 'not a phone'].each do |phone|
    it "rejects missing or ambiguous phone #{phone.inspect}" do
      expect { normalize(phone) }.to raise_error(CustomExceptions::DataImport::InvalidCsvError)
    end
  end
end
