class Custom::DataImports::Data7::Normalizer
  def self.call(row)
    new(row).perform
  end

  def initialize(row)
    @row = row
    @warnings = []
  end

  def perform
    invalid!('NomeCliente is required.') if @row['NomeCliente'].blank?
    country = normalized_country
    phone = normalized_phone(country)
    fields = { 'name' => @row['NomeCliente'].strip, 'phone_number' => phone.e164,
               'country' => phone.country || country, 'email' => normalized_email }
    [fields, @warnings]
  end

  private

  def normalized_country
    country = @row['Pais'].to_s.upcase
    return country if Phonelib.phone_data.key?(country)

    @warnings << 'country_defaulted'
    'BR'
  end

  def normalized_phone(country)
    raw = @row['Celular'].to_s.strip
    invalid!('Celular is required.') if raw.blank?
    invalid!('Invalid phone number.') unless raw.match?(/\A\+?[\d\s().-]+\z/)
    parse_phone(raw, country)
  end

  def parse_phone(raw, country)
    digits = raw.gsub(/\D/, '')
    digits = brazilian_number(digits) if country == 'BR' && !raw.start_with?('+')
    international = raw.start_with?('+') || country == 'BR'
    digits = Whatsapp::PhoneNormalizers::BrazilPhoneNormalizer.new.normalize(digits) if international
    parsed = Phonelib.parse(international ? "+#{digits}" : digits, country)
    invalid!('Invalid phone number.') unless parsed.valid?
    parsed
  end

  def brazilian_number(digits)
    digits = "55#{digits}" if digits.length.in?([10, 11])
    invalid!('Brazilian phones require an area code.') unless digits.start_with?('55') && digits.length.in?([12, 13])
    digits
  end

  def normalized_email
    email = @row['EMail'].to_s.strip.downcase
    return email if email.blank? || email.match?(Devise.email_regexp)

    @warnings << 'email_discarded'
    ''
  end

  def invalid!(message)
    raise CustomExceptions::DataImport::InvalidCsvError, message
  end
end
