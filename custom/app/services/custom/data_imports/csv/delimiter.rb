require 'csv'

class Custom::DataImports::Csv::Delimiter
  SEPARATORS = [',', ';', "\t", '|'].freeze
  CONTACT_HEADERS = %w[name email identifier phone_number].freeze

  def self.detect(io, headers: CONTACT_HEADERS, strip: false)
    candidates = SEPARATORS.map do |separator|
      columns = parse_header(io, separator, strip)
      [separator, columns, (columns & headers).size]
    end
    score = candidates.map(&:last).max
    best = candidates.select { |candidate| candidate.last == score }
    return ',' if best.first.last.zero?

    if best.pluck(1).uniq.size > 1
      raise CustomExceptions::DataImport::InvalidCsvError, 'Ambiguous CSV separator. Use a single separator consistently in the header.'
    end

    best.first.first
  ensure
    io.rewind
  end

  def self.parse_header(io, separator, strip)
    io.rewind
    columns = CSV.new(io, col_sep: separator, skip_blanks: true,
                          max_field_size: DataImports::Csv::UploadValidator::MAX_FIELD_SIZE).shift || []
    strip ? columns.map { |value| value.to_s.strip } : columns
  rescue CSV::MalformedCSVError
    []
  end
  private_class_method :parse_header
end
