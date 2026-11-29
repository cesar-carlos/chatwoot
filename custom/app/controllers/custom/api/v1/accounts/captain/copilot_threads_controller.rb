# frozen_string_literal: true

# FORK: allow new Copilot threads when the account uses its own OpenAI hook (BYOK).
module Custom::Api::V1::Accounts::Captain::CopilotThreadsController
  private

  def build_copilot_response(copilot_message)
    return super unless Current.account.feature_enabled?('captain_integration') &&
                        Custom::Llm::AccountCredential.using_account_hook?(Current.account)

    enqueue_copilot_response(copilot_message)
  end
end
