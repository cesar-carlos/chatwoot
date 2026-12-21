# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::MessageDeleteSyncService
  DELETED_VIA_KEY = 'deleted_via_evolution_go_webhook'

  pattr_initialize [:channel!, :data!]

  def perform
    return unless mark_inbound_deleted_enabled?

    key = extract_key
    return if key.blank? || key[:id].blank?

    message = find_message(key[:id])
    if message.blank?
      Custom::Whatsapp::EvolutionGo::MutationStatsRecorder.record!(channel, 'inbound_delete_skipped')
      return
    end

    soft_delete!(message)
  end

  private

  def mark_inbound_deleted_enabled?
    Custom::Whatsapp::EvolutionGo::ProviderConfig.enabled?(channel.provider_config, 'mark_inbound_deleted')
  end

  def extract_key
    Custom::Whatsapp::EvolutionGo::MessageDeletePayloadExtractor.normalize_key(
      (data.with_indifferent_access[:key] || data).with_indifferent_access
    )
  end

  def find_message(source_id)
    Custom::Whatsapp::EvolutionGo::MessageLookup.find(channel.inbox, source_id)
  end

  def soft_delete!(message)
    return if message.content_attributes&.dig('deleted')

    # Keep original content/attachments so agents can still read what was deleted.
    message.update!(
      content_attributes: (message.content_attributes || {}).merge(
        'deleted' => true,
        DELETED_VIA_KEY => true,
        'deleted_at' => Time.current.utc.iso8601(3)
      )
    )
  end
end
