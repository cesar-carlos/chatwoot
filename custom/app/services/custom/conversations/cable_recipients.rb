# frozen_string_literal: true

class Custom::Conversations::CableRecipients
  include Events::Types

  ACCESS_REVOKED = 'conversation.access_revoked'
  CONVERSATION_EVENTS = [
    MESSAGE_CREATED,
    MESSAGE_UPDATED,
    FIRST_REPLY_CREATED,
    CONVERSATION_CREATED,
    CONVERSATION_BOT_HANDOFF,
    ACCESS_REVOKED,
    CONVERSATION_READ,
    CONVERSATION_STATUS_CHANGED,
    CONVERSATION_UPDATED,
    CONVERSATION_TYPING_ON,
    CONVERSATION_TYPING_OFF,
    ASSIGNEE_CHANGED,
    TEAM_CHANGED,
    CONVERSATION_CONTACT_CHANGED,
    CONVERSATION_MENTIONED
  ].freeze

  def self.for_delivery(tokens, event_name, data, refreshed)
    return tokens unless tokens.present? && CONVERSATION_EVENTS.include?(event_name)

    account = refreshed&.account || Account.find_by(id: data[:account_id])
    return [] unless account

    new(account, tokens, event_name, data).perform(refreshed, delivery: true)
  end

  def initialize(account, tokens, event_name, data)
    @account = account
    @tokens = tokens
    @event_name = event_name
    @data = data
  end

  def perform(refreshed = nil, delivery: false)
    conversation = refreshed || conversation_for_event
    return contact_only_tokens unless conversation

    candidates = delivery ? current_recipients(conversation) : tokens
    allowed = Custom::Conversations::EventRecipientService.new(account: account, conversation: conversation, tokens: candidates).perform
    event_name == ACCESS_REVOKED ? candidates - allowed : allowed
  end

  private

  attr_reader :account, :tokens, :event_name, :data

  def conversation_for_event
    display_id =
      case event_name
      when MESSAGE_CREATED, MESSAGE_UPDATED, FIRST_REPLY_CREATED
        data[:conversation_id]
      when CONVERSATION_TYPING_ON, CONVERSATION_TYPING_OFF
        data.dig(:conversation, :id)
      else
        data[:id]
      end

    account.conversations.find_by(display_id: display_id)
  end

  # Membership can change in the queue. Subtract only user tokens, never contact sessions.
  def current_recipients(conversation)
    memberships = account.account_users
    inbox_user_ids = InboxMember.where(inbox_id: conversation.inbox_id).select(:user_id)
    viewers = memberships.administrator.or(memberships.where(user_id: inbox_user_ids))
    tokens - User.where(pubsub_token: tokens).where.not(id: viewers.select(:user_id)).pluck(:pubsub_token)
  end

  def contact_only_tokens
    tokens - User.where(pubsub_token: tokens).pluck(:pubsub_token)
  end
end
