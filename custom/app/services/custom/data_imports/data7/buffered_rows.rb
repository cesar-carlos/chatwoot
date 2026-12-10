# Track physical ranges and retain unconsumed lookahead without guessing record boundaries.
class Custom::DataImports::Data7::BufferedRows
  attr_reader :location

  def initialize(source, total_lines)
    @source = source
    @total_lines = total_lines
    @line = 0
    @pending = []
  end

  def shift
    unless @pending.empty?
      row, @location = @pending.shift
      return row
    end
    start = @line + 1
    loop do
      start = @line + 1
      row = @source.shift
      return unless row

      @line = @source.respond_to?(:line_number) ? @source.line_number : @line + [@source.line.count("\n"), 1].max
      start = @source.line_start if @source.respond_to?(:line_start)
      @location = { 'line_start' => start, 'line_end' => @line }
      return row unless row.empty?
    end
  rescue CSV::MalformedCSVError
    @location = { 'line_start' => start, 'line_end' => @total_lines, 'unprocessed' => true }
    raise
  end

  def unshift(row)
    @pending.unshift([row, @location.dup])
  end
end
