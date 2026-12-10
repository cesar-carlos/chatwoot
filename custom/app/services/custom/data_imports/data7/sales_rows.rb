require 'csv'

class Custom::DataImports::Data7::SalesRows
  attr_reader :line_number, :line_start

  def initialize(content, delimiter)
    @lines = content.each_line
    @line_number = 0
    @options = { col_sep: delimiter }
  end

  def shift
    loop do
      line = @lines.next
      @line_number += 1
      next if line.blank?

      @line_start = @line_number
      return parse(line)
    end
    nil
  rescue CSV::MalformedCSVError => e
    raise CSV::MalformedCSVError.new(e.message.sub(/ in line \d+\.\z/, ''), @line_number)
  end

  private

  def parse(line)
    CSV.parse_line(line, **@options)
  rescue CSV::MalformedCSVError => e
    # Sales exports have one physical record per line, except the explicit email continuation.
    # Never let an opening product quote consume another contact's line.
    row = CSV.parse_line(line, **@options, liberal_parsing: true)
    raise e if row.first(25).any? { |value| value.to_s.include?('"') }

    row
  end
end
