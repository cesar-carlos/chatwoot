# frozen_string_literal: true

module Custom::AsyncDispatcher
  # Only ActionCable consumes these events. Deduplication can delete the record before a queued job loads it.
  SYNC_ONLY_EVENTS = [Events::Types::NOTIFICATION_CREATED, Events::Types::NOTIFICATION_UPDATED].freeze

  def dispatch(event_name, ...)
    return if SYNC_ONLY_EVENTS.include?(event_name)

    super
  end

  def listeners
    super + [
      Custom::Whatsapp::Evolution::TypingListener.instance,
      Custom::Whatsapp::EvolutionGo::TypingListener.instance
    ]
  end
end
