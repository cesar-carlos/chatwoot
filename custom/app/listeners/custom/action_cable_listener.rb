# frozen_string_literal: true

module Custom::ActionCableListener
  include Events::Types

  # Enterprise assumes a mention grants access and sends a second copy of the note.
  # Persist valid participants first, then use a single, permission-filtered broadcast.
  def message_created(event)
    message = event.data[:message]
    Messages::MentionService.new(message: message).register_participants if message.private?
    broadcast_message_event(message, MESSAGE_CREATED)
  end

  def assignee_changed(event)
    broadcast_to_inbox_members(event, ASSIGNEE_CHANGED, automatic_assignment: automatic_assignment?(event))
    broadcast_revocations(event)
  end

  def team_changed(event)
    super
    # A combined transfer already emitted the removal on assignee.changed.
    changes = event.data[:changed_attributes].to_h.stringify_keys
    broadcast_revocations(event) unless changes.key?('assignee_id') || changes.key?('assignee_agent_bot_id')
  end

  def notification_created(event)
    return unless notification_visible?(event.data[:notification])

    super
  end

  def notification_updated(event)
    return unless notification_visible?(event.data[:notification])

    super
  end

  private

  # The Enterprise prefilter does not know the fork's team scope. Apply all scopes together in broadcast.
  def inbox_user_tokens(conversation)
    user_tokens(conversation.account, conversation.inbox.members)
  end

  def broadcast_revocations(event)
    changes = event.data[:changed_attributes].to_h.stringify_keys
    # No previous viewer exists when the conversation is created with an assignment.
    return if changes.empty? || changes.key?('id')

    conversation, account = extract_conversation_and_account(event)
    recipients = Custom::Conversations::EventRecipientService.new(
      account: account, conversation: conversation, tokens: inbox_user_tokens(conversation)
    )
    revoked = recipients.revoked_tokens(changes)
    return if revoked.empty?

    # Bypass broadcast_payload: even the performer is private after access is lost.
    ActionCableBroadcastJob.perform_later(revoked, Custom::Conversations::CableRecipients::ACCESS_REVOKED,
                                          { account_id: account.id, id: conversation.display_id })
  end

  def broadcast(account, tokens, event_name, data, contact: {})
    if Custom::Conversations::CableRecipients::CONVERSATION_EVENTS.include?(event_name)
      tokens = Custom::Conversations::CableRecipients.new(account, tokens, event_name, data).perform
    end

    super(account, tokens, event_name, data, contact: contact)
  end

  def notification_visible?(notification)
    Custom::Notification::AccessibleScope.for(user: notification.user, account: notification.account).exists?(notification.id)
  end
end
