module Custom::Llm::ChatgptPlan::CopilotTransport
  private

  def build_chat
    return super unless @run.respond_to?(:personal_chatgpt?) && @run.personal_chatgpt?

    service = @run.personal_chatgpt_service
    @model = service.connection.model
    @llm_protocol = :responses
    llm = chat.with_provider_options(text: { format: { type: 'json_object' } }).with_tools(*Array(@tools))
    llm.add_message(role: :user, content: 'Respond with valid JSON.')
    setup_event_handlers(setup_system_instructions(llm))
  end
end
