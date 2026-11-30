class Custom::Llm::ChatgptPlan::Provider < RubyLLM::Providers::OpenAI
  MAX_MODEL_CALLS = 20

  protocol :responses, Custom::Llm::ChatgptPlan::Protocol

  def initialize(config, service:, failure_class: nil)
    super(config)
    @service = service
    @calls = 0
    @failure_class = failure_class
  end

  def slug
    'chatgpt'
  end

  def complete(messages, tools:, model:, **options)
    @calls += 1
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Model-call limit reached' if @calls > MAX_MODEL_CALLS

    wire = Custom::Llm::ChatgptPlan::Protocol.new(self, model)
    body = wire.render(messages, tools: tools, temperature: nil, schema: options[:schema], tool_prefs: options[:tool_prefs],
                                 provider_options: options.fetch(:provider_options, {}), stream: true)
    body[:tools] = [{ type: 'namespace', name: 'chatwoot', tools: body[:tools] }] if body[:tools].present?
    result = @service.complete(body)
    wire.decode(result)
  rescue Custom::Llm::ChatgptPlan::Unavailable, Custom::Llm::ChatgptPlan::InvalidResponse
    raise unless @failure_class

    raise @failure_class, I18n.t('chatgpt_connection.unavailable')
  end
end
