# Retain lookahead when a recovery attempt does not consume the next record.
class Custom::DataImports::Data7::BufferedRows
  def initialize(source)
    @source = source
    @pending = []
  end

  def shift
    @pending.empty? ? @source.shift : @pending.shift
  end

  def unshift(row)
    @pending.unshift(row)
  end
end