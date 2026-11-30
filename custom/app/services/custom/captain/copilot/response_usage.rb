# frozen_string_literal: true

class Custom::Captain::Copilot::ResponseUsage
  def self.record(account:, credential:)
    return false if %i[hook chatgpt].include?(credential&.dig(:source))

    account.increment_response_usage
    true
  end
end
