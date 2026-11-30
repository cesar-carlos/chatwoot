# Transport must yield parsed SSE events and enforce its own request deadline.
# Collect privately so a partial stream never becomes a successful task result.
class Custom::Llm::ChatgptPlan::Responses
  def initialize(transport:)
    @transport = transport
  end

  def generate(model:, input:)
    validate_input!(model, input)

    text = +''
    completed = false
    @transport.call(model: model, input: input, store: false, stream: true) do |event|
      raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Event received after completion' if completed

      case event.fetch('type')
      when 'response.output_text.delta'
        delta = event['delta']
        raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Invalid text delta' unless delta.is_a?(String)

        text << delta
      when 'response.completed'
        completed = true
      when 'response.failed', 'response.incomplete', 'error'
        # Never include upstream payloads: they can contain conversation data.
        raise Custom::Llm::ChatgptPlan::InvalidResponse, 'ChatGPT response did not complete'
      end
    end
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'ChatGPT stream ended before completion' unless completed

    { message: text, provider: 'chatgpt' }
  end

  private

  def validate_input!(model, input)
    valid = model.is_a?(String) && !model.empty? && input.is_a?(Array) && !input.empty?
    raise ArgumentError, 'A model and input messages are required' unless valid
  end
end
