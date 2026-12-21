# frozen_string_literal: true

module Custom::Whatsapp::EvolutionGo::MessageLookup
  module_function

  # Older deployments could save an agent send and its phone echo with the same ID.
  # Provider timestamps can precede the original row, so created_at is not authoritative.
  def find(inbox, source_id)
    return if source_id.blank?

    matches = inbox.messages.where(source_id: source_id).reorder(:id).to_a
    matches.find { |message| !message.content_attributes&.dig('external_echo') } || matches.first
  end
end
