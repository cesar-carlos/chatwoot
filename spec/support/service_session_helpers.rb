module ServiceSessionHelpers
  # Insert historical messages without sending messages or changing conversation
  # state through callbacks. Production report queries still run against real SQL.
  def insert_support_messages(event, count: 3, **attributes)
    insert_cycle_messages(event, count: count, sender_type: 'User', sender_id: event.user_id,
                                 message_type: Message.message_types.fetch('outgoing'), content: 'Support response',
                                 **attributes)
  end

  def insert_contact_messages(event, count: 3, **attributes)
    contact_id = Conversation.where(id: event.conversation_id).pick(:contact_id)
    insert_cycle_messages(event, count: count, sender_type: 'Contact', sender_id: contact_id,
                                 message_type: Message.message_types.fetch('incoming'), content: 'Customer message',
                                 **attributes)
  end

  def insert_agent_audio_messages(event, count: 1, **attributes)
    ids = insert_support_messages(event, count: count, content: nil, **attributes)
    attach_audio_attachments(event.account_id, ids)
  end

  def insert_phone_echo_messages(event, count: 1, **attributes)
    insert_cycle_messages(
      event,
      count: count,
      sender_type: nil,
      sender_id: nil,
      message_type: Message.message_types.fetch('outgoing'),
      status: Message.statuses.fetch('delivered'),
      content: 'Phone reply',
      content_attributes: { external_echo: true, phone_sent: true },
      **attributes
    )
  end

  def insert_cycle_messages(event, count:, **attributes)
    timestamp = event.event_start_time + ((event.event_end_time - event.event_start_time) / 2)
    rows = Array.new(count) do
      {
        account_id: event.account_id, inbox_id: event.inbox_id, conversation_id: event.conversation_id,
        private: false, status: Message.statuses.fetch('sent'), content_attributes: {}, additional_attributes: {},
        created_at: timestamp, updated_at: timestamp
      }.merge(attributes)
    end
    return [] if rows.empty?

    Message.insert_all!(rows, returning: %w[id]).rows.flatten # rubocop:disable Rails/SkipsModelValidations
  end

  def attach_audio_attachments(account_id, message_ids)
    now = Time.current
    rows = Array(message_ids).map do |message_id|
      { account_id: account_id, message_id: message_id, file_type: Attachment.file_types.fetch('audio'),
        created_at: now, updated_at: now }
    end
    Attachment.insert_all!(rows) if rows.any? # rubocop:disable Rails/SkipsModelValidations
  end
end

RSpec.configure do |config|
  config.include ServiceSessionHelpers, service_sessions: true
end
