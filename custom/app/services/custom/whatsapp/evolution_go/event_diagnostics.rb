# frozen_string_literal: true

module Custom::Whatsapp::EvolutionGo::EventDiagnostics
  module_function

  def record(channel, event, reason, attempt: nil, status: {})
    labels = { channel: channel.id, event: event, reason: reason, attempt: attempt }.compact
    labels[:chat] = status[:chat_kind] if %w[group status lid direct unknown].include?(status[:chat_kind])
    labels[:status] = status[:status] if %w[delivered read].include?(status[:status])
    ActiveSupport::Notifications.instrument('event.evolution_go', labels)
    level = reason == :message_not_found ? :warn : :debug
    Rails.logger.public_send(level, "[EVOLUTION_GO] #{labels.map { |key, value| "#{key}=#{value}" }.join(' ')}")
  end
end
