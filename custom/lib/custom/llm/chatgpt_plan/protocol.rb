# Keep RubyLLM wire parsing isolated here; contract tests cover dependency upgrades.
class Custom::Llm::ChatgptPlan::Protocol < RubyLLM::Providers::OpenAI::Responses
  def decode(data)
    parse_completion_body(data, raw: data)
  end

  private

  def format_item(message, caching: nil)
    return message.raw_content if message.role == :user && message.raw_content.is_a?(Array)

    super
  end
end
