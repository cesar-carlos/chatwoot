class Custom::ChatgptReplySuggestionService
  include Captain::Copilot::ConversationAccess

  def initialize(request, conversation_id, membership_id)
    @request = request
    @thread = request.copilot_thread
    @conversation_id = conversation_id
    @membership = AccountUser.find_by(id: membership_id, account_id: @thread.account_id, user_id: @thread.user_id)
  end

  def perform
    return if finished?

    authorize!
    target = latest_message
    raise Custom::Llm::ChatgptPlan::Unavailable unless target&.incoming?

    result = generate

    authorize!
    raise Custom::Llm::ChatgptPlan::Unavailable unless latest_message&.id == target.id

    persist(content: result[:message], reply_suggestion: true)
  rescue Custom::Llm::ChatgptPlan::Unavailable, Custom::Llm::ChatgptPlan::InvalidResponse
    persist(content: I18n.t('chatgpt_connection.unavailable'), status: 'failed')
  end

  private

  def authorize!
    raise Custom::Llm::ChatgptPlan::Unavailable unless @membership

    @service ||= Custom::ChatgptConnectionService.new(@membership)
    @service.ensure_background!
  end

  def latest_message
    conversation = accessible_conversation(account: @thread.account, user: @membership.user, display_id: @conversation_id)
    raise Custom::Llm::ChatgptPlan::Unavailable unless conversation

    conversation.messages.where(private: false).reorder(id: :desc).first
  end

  def generate
    result = Custom::Llm::ChatgptPlan::Context.set(service: @service) do
      Captain::ReplySuggestionService.new(account: @thread.account, user: @membership.user,
                                          conversation_display_id: @conversation_id).perform
    end
    raise Custom::Llm::ChatgptPlan::Unavailable if result[:error] || result[:message].blank?

    result
  end

  def finished?
    @request.reload.message['status'] == 'stopped' || @thread.copilot_messages.assistant.exists?
  end

  def persist(**message)
    @thread.with_lock do
      return if @request.reload.message['status'] == 'stopped' || @thread.copilot_messages.assistant.exists?

      @thread.copilot_messages.create!(message_type: :assistant, message: message)
    end
  end
end
