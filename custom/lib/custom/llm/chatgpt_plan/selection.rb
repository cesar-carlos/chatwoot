class Custom::Llm::ChatgptPlan::Selection
  def initialize(enabled: false, approved: false, participants: [])
    @enabled = enabled
    @approved = approved
    @participants = participants
  end

  def resolve(provider:, account_id:, user_id:, operation:, context:)
    return :api if provider == 'api'
    raise ArgumentError, 'Unknown AI provider' unless provider == 'chatgpt'

    eligible = [@enabled, @approved, context.fetch(:member), context.fetch(:connected)].all?(true) &&
               @participants.include?([account_id, user_id]) && Custom::Llm::ChatgptPlan::PERSONAL_OPERATIONS.include?(operation)
    raise Custom::Llm::ChatgptPlan::Unavailable, 'ChatGPT plan is unavailable for this operation' unless eligible

    :chatgpt
  end
end
