# frozen_string_literal: true

module Custom::AsyncDispatcher
  def dispatch(event_name, ...)
    # Only ActionCable handles updates. Deduplication can delete the notification before a queued job loads it.
    return if event_name == Events::Types::NOTIFICATION_UPDATED

    super
  end

  def listeners
    super + [
      Custom::Whatsapp::Evolution::TypingListener.instance,
      Custom::Whatsapp::EvolutionGo::TypingListener.instance
    ]
  end
end
