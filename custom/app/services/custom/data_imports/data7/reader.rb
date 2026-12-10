require 'csv'

class Custom::DataImports::Data7::Reader
  HEADERS = %w[NomeCliente Celular Pais EMail].freeze

  def self.normalize_header(header)
    value = header.to_s.strip
    value == 'Email' ? 'EMail' : value
  end

  def initialize(attachment)
    @attachment = attachment
  end

  def each(&)
    return enum_for(:each) unless block_given?

    @attachment.open do |file|
      read_file(file, &)
    end
  rescue CSV::MalformedCSVError => e
    fail_format(e.message)
  end

  private

  def read_file(file)
    csv = prepare_file(file)
    number = 0
    while (result = read_record(csv, number + 1))
      number += 1
      fail_format('The file exceeds the row limit.') if number > DataImports::Csv::UploadValidator::MAX_ROWS
      yield(*result)
      break if result.last['unprocessed']
    end
    fail_format('The file must contain at least one record.') if number.zero?
  end

  def prepare_file(file)
    content = file.read.force_encoding(Encoding::UTF_8)
    fail_format('Invalid UTF-8 encoding.') unless content.valid_encoding?
    content = content.delete_prefix("\uFEFF").gsub("\r\n", "\n")
    @total_lines = content.lines.count
    csv = Custom::DataImports::Data7::BufferedRows.new(parser(content), @total_lines)
    @headers = Array(csv.shift).map { |header| self.class.normalize_header(header) }
    validate_headers
    @recovery = Custom::DataImports::Data7::RowRecovery.new(@headers)
    csv
  end

  def read_record(csv, number)
    row = csv.shift
    return unless row

    location = csv.location.dup
    row, warnings = recover_row(row, csv, number)
    location['line_end'] = csv.location['line_end'] if warnings.include?('email_line_break_recovered')
    [fields(row, number), number, warnings, nil, location]
  rescue CustomExceptions::DataImport::InvalidCsvError => e
    [{}, number, [], e.message, location]
  rescue CSV::MalformedCSVError
    location ||= csv.location.dup
    location['line_end'] = @total_lines
    location['unprocessed'] = true
    [{}, number, [], 'CSV boundaries are ambiguous. Correct this source range and reimport it.', location]
  end

  def recover_row(row, csv, number)
    validate_fields(row, number)
    row, warnings = row.size == @headers.size ? [row, []] : @recovery.recover(row, csv)
    validate_row(row, number)
    [row, warnings]
  end

  def parser(content)
    delimiter = Custom::DataImports::Csv::Delimiter.detect(StringIO.new(content), headers: HEADERS + ['Email'], strip: true)
    columns = Array(CSV.parse_line(content.lines.first.to_s, col_sep: delimiter)).map { |header| self.class.normalize_header(header) }
    return Custom::DataImports::Data7::SalesRows.new(content, delimiter) if columns == Custom::DataImports::Data7::RowRecovery::EXPORT_HEADERS

    CSV.new(content, headers: false, col_sep: delimiter, skip_blanks: false)
  end

  def validate_headers
    missing = HEADERS - @headers
    fail_format("Missing required columns: #{missing.join(', ')}.") if missing.any?
    fail_format('Repeated required columns.') if HEADERS.any? { |header| @headers.count(header) > 1 }
  end

  def validate_row(row, number)
    fail_format('The file exceeds the row limit.') if number > DataImports::Csv::UploadValidator::MAX_ROWS
    fail_format("Record #{number} has a different number of columns.") if row.length != @headers.length
    validate_fields(row, number)
  end

  def validate_fields(values, number)
    return unless values.any? { |value| value.to_s.bytesize > DataImports::Csv::UploadValidator::MAX_FIELD_SIZE }

    fail_format("Record #{number} exceeds the field limit.")
  end

  def fields(row, number)
    if @headers.include?(DataImports::Csv::RejectedRowsFormat::VERSION_COLUMN)
      return DataImports::Csv::RejectedRowsFormat.decode_row(@headers.zip(row).to_h, row_number: number).slice(*HEADERS)
    end

    HEADERS.index_with { |header| row[@headers.index(header)].to_s.strip }
  end

  def fail_format(reason)
    raise CustomExceptions::DataImport::InvalidCsvError, I18n.t('data_imports_data7.invalid_format', reason: reason)
  end
end
