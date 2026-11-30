class Custom::Llm::ChatgptPlan::TaskCompletion
  def initialize(service)
    @service = service
  end

  def generate(messages, tools:, schema:)
    return @service.generate(messages: messages) unless schema || tools.any?

    @service.ensure_api_dependencies! if tools.any?
    chat = Custom::Llm::ChatgptPlan::Chat.new(service: @service)
    chat.with_schema(schema) if schema
    chat.with_tools(*tools)
    messages.each { |message| chat.add_message(message) }
    answer = chat.complete
    { message: schema ? answer.parsed : answer.content, provider: 'chatgpt' }
  end
end
