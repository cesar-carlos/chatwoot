module Custom::CopilotRun
  def self.prepended(base)
    base.before_create :capture_personal_provider
  end

  def personal_chatgpt?
    turn.context['ai_provider'] == 'chatgpt'
  end

  def personal_chatgpt_service
    membership = AccountUser.find_by(account_id: account_id, user_id: user_id)
    unless membership && turn.context['chatgpt_account_user_id'] == membership.id
      raise Custom::Llm::ChatgptPlan::Unavailable, 'Account membership was removed'
    end

    Custom::ChatgptConnectionService.new(membership).tap do |service|
      service.ensure_background!
      service.ensure_api_dependencies!
    end
  end

  def record_cost!(amount)
    return super unless personal_chatgpt?

    turn.update!(cost_complete: false)
  end

  private

  def capture_personal_provider
    return unless is_a?(CopilotRun::Turn)

    membership = AccountUser.find_by(account_id: account_id, user_id: user_id)
    selected = Custom::ChatgptConnection.find_by(account_user: membership)&.provider || 'api'
    self.context = context.merge('ai_provider' => selected, 'chatgpt_account_user_id' => selected == 'chatgpt' ? membership.id : nil)
  end

  public

  def ensure_can_continue!(credits: true)
    if personal_chatgpt?
      personal_chatgpt_service
      return super(credits: false)
    end

    super(credits: credits && !Custom::Llm::AccountCredential.using_account_hook?(account))
  rescue Custom::Llm::ChatgptPlan::Unavailable
    raise Captain::Copilot::LimitExceededError, I18n.t('chatgpt_connection.unavailable')
  end
end
