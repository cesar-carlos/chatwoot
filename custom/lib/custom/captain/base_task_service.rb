module Custom::Captain::BaseTaskService
  private

  def counts_toward_usage?
    return false if Custom::Llm::ChatgptPlan::Context.service

    super
  end

  def make_api_call(messages:, model: nil, feature: nil, schema: nil, tools: [])
    service = Custom::Llm::ChatgptPlan::Context.service
    return super unless service
    return { error: I18n.t('captain.disabled') } unless captain_tasks_enabled?

    input = if %w[summarize reply_suggestion].include?(event_name)
              Custom::Llm::ChatgptPlan::Attachments.append(messages, conversation: conversation, service: service)
            else
              messages
            end
    response = Custom::Llm::ChatgptPlan::TaskCompletion.new(service).generate(input, tools: tools, schema: schema)
    response[:follow_up_context] = build_follow_up_context(messages, response) if build_follow_up_context?
    response
  end
end
