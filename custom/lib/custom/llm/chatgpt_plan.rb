# frozen_string_literal: true

# Independent protocol boundary. No credentials, persistence or network transport
# are installed until the hosted application's OAuth grant is approved.
module Custom::Llm::ChatgptPlan
  class Unavailable < StandardError; end
  class InvalidResponse < StandardError; end

  PERSONAL_OPERATIONS = %w[rewrite summarize follow_up reply_suggestion copilot].freeze
end
