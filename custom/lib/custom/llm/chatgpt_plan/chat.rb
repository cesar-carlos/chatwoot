# Reuse RubyLLM's tool approval/execution and history loop, with an isolated transport.
class Custom::Llm::ChatgptPlan::Chat < RubyLLM::Chat
  def initialize(service:, failure_class: nil)
    service.ensure_allowed!
    context = RubyLLM.context { |config| config.openai_api_key = 'unused-personal-transport' }
    super(model: service.connection.model, provider: :openai, protocol: :responses, assume_model_exists: true, context: context)
    @provider = Custom::Llm::ChatgptPlan::Provider.new(context.config, service: service, failure_class: failure_class)
  end

  def add_message(message)
    values = message.is_a?(Hash) ? message : {}
    if values[:content].is_a?(Array)
      return super(role: values.fetch(:role), content: nil,
                   raw_content: [{ type: 'message', role: values.fetch(:role).to_s, content: values[:content] }])
    end

    super
  end
end
