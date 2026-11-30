# Only the terminal payload may trigger RubyLLM tool execution or become an answer.
class Custom::Llm::ChatgptPlan::Completion
  ALLOWED_FIELDS = %i[model input instructions stream store include tools tool_choice parallel_tool_calls text reasoning].freeze

  def self.call(client:, token:, body:)
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Unsupported ChatGPT request fields' if (body.keys - ALLOWED_FIELDS).any?

    result = nil
    client.stream(token, body.merge(store: false, stream: true)) do |event|
      raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Event after completion' if result

      case event['type']
      when 'response.completed'
        result = event['response']
        raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Invalid completed response' unless valid?(result)
      when 'response.failed', 'response.incomplete', 'error'
        raise Custom::Llm::ChatgptPlan::Unavailable, 'ChatGPT response did not complete'
      end
    end
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Incomplete response' unless result

    result
  end

  def self.valid?(result)
    result.is_a?(Hash) && result['status'] == 'completed' && result['output'].is_a?(Array)
  end
end
