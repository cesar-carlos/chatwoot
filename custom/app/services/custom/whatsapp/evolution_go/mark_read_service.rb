# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::MarkReadService
  # /message/markread accepts a list; keep batches small and move them off the
  # conversation request. Cap the backlog so one open cannot enqueue unbounded work.
  READ_BATCH_SIZE = 20
  MAX_UNREAD_IDS = 100
  ATTRIBUTES_SQL = "(messages.content_attributes #>> '{}')::jsonb"

  pattr_initialize [:conversation!]

  # Exclude imports and rows attributed to Evolution API after a provider
  # change. An ID prefix alone does not establish the origin of a message.
  def self.candidates(conversation)
    conversation.messages.incoming
                .where(account_id: conversation.account_id, inbox_id: conversation.inbox_id, private: false, status: %i[sent delivered])
                .where("BTRIM(messages.source_id) <> ''")
                .where("(#{ATTRIBUTES_SQL} ->> 'history_import') IS DISTINCT FROM 'true'")
                .where("#{ATTRIBUTES_SQL} ->> 'evolution_remote_jid' IS NULL")
                .reorder(created_at: :desc, id: :desc)
  end

  def perform(since: conversation.agent_last_seen_at, through: Time.current)
    return unless evolution_go_inbox?
    return unless mark_read_on_open?

    rows = messages_in_window(since, through)
    return if rows.empty?

    peer = mark_read_peer(rows.first.last.presence)
    return if peer.blank?

    Custom::Whatsapp::EvolutionGo::MarkReadJob.enqueue_once(conversation.inbox.channel, peer, rows.map(&:first))
  rescue StandardError => e
    Rails.logger.warn "[EVOLUTION_GO] mark read on open failed conversation=#{conversation.id}: #{e.class}"
  end

  private

  def messages_in_window(since, through)
    scope = self.class.candidates(conversation).where(created_at: ..through)
    scope = scope.created_since(since) if since
    scope.limit(MAX_UNREAD_IDS).pluck(:source_id, Arel.sql("#{ATTRIBUTES_SQL} ->> 'evolution_go_remote_jid'"))
  end

  def evolution_go_inbox?
    conversation.inbox.channel.is_a?(Channel::Whatsapp) &&
      conversation.inbox.channel.provider == 'evolution_go'
  end

  def mark_read_on_open?
    Custom::Whatsapp::EvolutionGo::ProviderConfig.enabled?(
      conversation.inbox.channel.provider_config, 'mark_read_on_open'
    )
  end

  # Prefer @lid / stored remote JID (WITHOUT-9 PN) over phone/source_id WITH-9.
  def mark_read_peer(incoming_jid)
    Custom::Whatsapp::EvolutionGo::ChatJid.for_conversation(conversation, incoming_jid: incoming_jid).presence ||
      fallback_peer_from_source_id
  end

  def fallback_peer_from_source_id
    source_id = conversation.contact_inbox&.source_id.to_s
    return source_id if source_id.include?('@')

    digits = source_id.gsub(/\D/, '')
    digits.presence || conversation.contact&.phone_number.to_s.gsub(/\D/, '').presence
  end
end
