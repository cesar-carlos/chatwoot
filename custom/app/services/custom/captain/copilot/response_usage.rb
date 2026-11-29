# frozen_string_literal: true

class Custom::Captain::Copilot::ResponseUsage
  def self.record(account:, credential:)
    return false if credential&.dig(:source) == :hook

    account.increment_response_usage
    true
  end
end
