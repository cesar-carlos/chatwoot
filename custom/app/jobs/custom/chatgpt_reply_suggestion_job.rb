class Custom::ChatgptReplySuggestionJob < ApplicationJob
  self.enqueue_after_transaction_commit = true
  queue_as :default

  def perform(message_id, conversation_id, membership_id)
    request = CopilotMessage.find_by(id: message_id)
    return unless request

    Custom::ChatgptReplySuggestionService.new(request, conversation_id, membership_id).perform
  end
end
