# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::PollVoteWebhook
  # Go persists decrypted votes asynchronously with a five-second database timeout.
  SYNC_DELAY = 5.seconds

  def initialize(channel:, data:)
    @channel = channel
    @raw = data.is_a?(Hash) ? data.with_indifferent_access : {}
    @data = Custom::Whatsapp::Webhooks::EvolutionGoPayloadAdapter.canonicalize_data(data)
  end

  def perform
    message = Custom::Whatsapp::Webhooks::EvolutionGoPayloadAdapter.unwrap_nested_message(@data[:message])
    poll = Custom::Whatsapp::EvolutionGo::FieldDig.dig_field(message, 'pollUpdateMessage')
    return false unless poll.is_a?(Hash)

    schedule_sync(poll)
    true # A vote is an update, never a new conversation message.
  end

  private

  def schedule_sync(poll)
    key = Custom::Whatsapp::EvolutionGo::FieldDig.dig_field(poll, 'pollCreationMessageKey')
    return unless key.is_a?(Hash)

    source_id = Custom::Whatsapp::EvolutionGo::FieldDig.dig_field(key, 'ID', 'id')
    return unless source_id.is_a?(String) && source_id.present?

    message = @channel.inbox.messages.find_by(source_id: source_id)
    return unless message && matching_chat?(message)
    return unless Custom::Whatsapp::EvolutionGo::PollResultsSync.eligible?(message)

    Custom::Whatsapp::EvolutionGo::PollResultsSyncJob.set(wait: SYNC_DELAY).perform_later(@channel.id, message.id, expected_vote(poll))
  end

  def expected_vote(poll)
    key = @data[:key] || {}
    info = @raw[:Info] || {}
    voter = Custom::Whatsapp::EvolutionGo::FieldDig.dig_field(info, 'Sender', 'sender')
    voter ||= key[:participant] || (key[:remoteJid] unless key[:fromMe])
    timestamp_ms = Custom::Whatsapp::EvolutionGo::FieldDig.dig_field(poll, 'senderTimestampMS')
    { id: key[:id], voter: voter, timestamp: @data[:messageTimestamp], timestamp_ms: timestamp_ms }.compact.stringify_keys
  end

  def matching_chat?(message)
    key = @data[:key]
    return false unless key.is_a?(Hash)

    received = [key[:remoteJid], key[:remoteJidAlt]].compact_blank
    expected = [Custom::Whatsapp::EvolutionGo::ChatJid.for_message(message), message.content_attributes['evolution_go_remote_jid']].compact_blank
    received.intersect?(expected)
  end
end
