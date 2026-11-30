module ServiceSessionHelpers
  # Insert historical messages without sending messages or changing conversation
  # state through callbacks. Production report queries still run against real SQL.
  def insert_support_messages(event, count: 5, **attributes)
    timestamp = event.event_start_time + ((event.event_end_time - event.event_start_time) / 2)
    rows = Array.new(count) do
      {
        account_id: event.account_id, inbox_id: event.inbox_id, conversation_id: event.conversation_id,
        sender_type: 'User', sender_id: event.user_id, message_type: Message.message_types.fetch('outgoing'),
        private: false, status: Message.statuses.fetch('sent'), content: 'Support response',
        content_attributes: {}, additional_attributes: {}, created_at: timestamp, updated_at: timestamp
      }.merge(attributes)
    end
    Message.insert_all!(rows) if rows.any? # rubocop:disable Rails/SkipsModelValidations
  end
end

RSpec.configure do |config|
  config.include ServiceSessionHelpers, service_sessions: true
end
