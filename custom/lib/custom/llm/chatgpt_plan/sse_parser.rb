class Custom::Llm::ChatgptPlan::SseParser
  def initialize(&emit)
    @buffer = +''.b
    @emit = emit
  end

  def feed(chunk)
    @buffer << chunk.b
    while (match = @buffer.match(/\r?\n\r?\n/))
      frame = @buffer.slice!(0, match.end(0)).force_encoding(Encoding::UTF_8)
      emit_frame(frame)
    end
  rescue JSON::ParserError
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Invalid stream event'
  end

  def finish
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Truncated stream event' unless @buffer.strip.empty?
  end

  private

  def emit_frame(frame)
    data = frame.lines.filter_map { |line| line.delete_prefix('data:').strip if line.start_with?('data:') }.join("\n")
    return if data.empty? || data == '[DONE]'

    event = JSON.parse(data)
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Invalid stream event' unless event.is_a?(Hash) && event['type'].is_a?(String)

    @emit.call(event)
  end
end
