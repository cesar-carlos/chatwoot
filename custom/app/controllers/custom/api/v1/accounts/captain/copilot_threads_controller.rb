# frozen_string_literal: true

# FORK: allow new Copilot threads when the account uses its own OpenAI hook (BYOK).
module Custom::Api::V1::Accounts::Captain::CopilotThreadsController
  private

  def build_copilot_response(copilot_message)
    connection = Custom::ChatgptConnection.find_by(account_user: Current.account_user)
    if connection&.provider == 'chatgpt'
      unless Current.account.feature_enabled?('captain_integration')
        return create_failed_response(copilot_message,
                                      I18n.t('captain.copilot_disabled'))
      end

      return enqueue_personal_response(copilot_message)
    end

    return super unless Current.account.feature_enabled?('captain_integration') &&
                        Custom::Llm::AccountCredential.using_account_hook?(Current.account)

    enqueue_copilot_response(copilot_message)
  end

  def enqueue_personal_response(copilot_message)
    return enqueue_copilot_response(copilot_message) unless reply_suggestion?

    Custom::ChatgptReplySuggestionJob.perform_later(copilot_message.id, copilot_thread_params[:conversation_id], Current.account_user.id)
  end
end
