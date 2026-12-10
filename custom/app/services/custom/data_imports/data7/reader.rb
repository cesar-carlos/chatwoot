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
    content = file.read.force_encoding(Encoding::UTF_8)
    fail_format('Invalid UTF-8 encoding.') unless content.valid_encoding?
    csv = parser(content.delete_prefix("\uFEFF").gsub("\r\n", "\n"))
    @headers = Array(csv.shift).map { |header| self.class.normalize_header(header) }
    first = csv.shift
    validate_headers(first)
    csv = Custom::DataImports::Data7::BufferedRows.new(csv)
    @recovery = Custom::DataImports::Data7::RowRecovery.new(@headers)
    number = 0
    row = first
    while row
      number += 1
      fail_format('The file exceeds the row limit.') if number > DataImports::Csv::UploadValidator::MAX_ROWS
      begin
        row, warnings = recover_row(row, csv, number)
      rescue CustomExceptions::DataImport::InvalidCsvError => e
        yield({}, number, [], e.message)
        row = csv.shift
        next
      end
      yield fields(row, number), number, warnings
      row = csv.shift
    end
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

    CSV.new(content, headers: false, col_sep: delimiter, skip_blanks: true,
                     max_field_size: DataImports::Csv::UploadValidator::MAX_FIELD_SIZE)
  end

  def validate_headers(first)
    missing = HEADERS - @headers
    fail_format("Missing required columns: #{missing.join(', ')}.") if missing.any?
    fail_format('Repeated required columns.') if HEADERS.any? { |header| @headers.count(header) > 1 }
    fail_format('The file must contain at least one record.') unless first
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
