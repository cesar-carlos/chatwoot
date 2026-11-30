module Custom::Api::V1::Accounts::Captain::TasksController
  def self.prepended(base)
    base.around_action :with_personal_chatgpt
    base.rescue_from Custom::Llm::ChatgptPlan::Unavailable, Custom::Llm::ChatgptPlan::InvalidResponse, with: :chatgpt_unavailable
  end

  private

  def with_personal_chatgpt(&)
    return yield unless Current.account_user

    service = Custom::ChatgptConnectionService.new(Current.account_user)
    return yield unless service.connection.provider == 'chatgpt'

    service.authorize_operation!(action_name)

    validate_personal_task!

    Custom::Llm::ChatgptPlan::Context.set(service: service, &)
  end

  def validate_personal_task!
    valid = Custom::Llm::ChatgptPlan::TaskInput.valid?(action_name, params.to_unsafe_h)
    raise Custom::Llm::ChatgptPlan::Unavailable unless valid
  end

  def chatgpt_unavailable(error)
    code = error.respond_to?(:code) ? error.code : 'chatgpt_unavailable'
    render json: { error: I18n.t('chatgpt_connection.unavailable'), error_code: code }, status: :unprocessable_content
  end
end
