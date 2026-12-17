# frozen_string_literal: true

module Custom::Conversations::Resolver
  def resolve_or_create(&block)
    # FORK: stamp opened_by on create for automation conditions
    contact_inbox.with_lock do
      find_conversation || ::Conversation.create!(
        Custom::Conversations::OpenedByStamper.merge_create_params(
          block ? yield : conversation_params!
        )
      )
    end
  end

  private

  def find_conversation
    return wavoip_conversation if wavoip_inbox?
    return phone_conversation if inbox.channel.is_a?(Channel::Whatsapp) && inbox.channel.provider == 'default'

    super
  end

  # 360Dialog can only reply on the contact's phone-backed thread.
  def phone_conversation
    conversations = contact_inbox.contact.conversations.where(inbox_id: inbox.id)
    conversations = conversations.where.not(status: :resolved) unless inbox.lock_to_single_conversation?
    conversations.last
  end

  def wavoip_inbox?
    inbox.channel.is_a?(Channel::Wavoip)
  end

  def wavoip_conversation
    contact_inbox.conversations.order(created_at: :desc).first
  end
end
