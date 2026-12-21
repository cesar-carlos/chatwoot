# frozen_string_literal: true

class Custom::Whatsapp::Evolution::DeferredStatusJob < ApplicationJob
  queue_as :low

  MAX_ATTEMPTS = 6
  DEFER_WAIT = 5.seconds

  retry_on StandardError, wait: DEFER_WAIT, attempts: MAX_ATTEMPTS do |job, error|
    Rails.logger.warn(
      "[EVOLUTION] deferred status dropped inbox=#{job.arguments.first} " \
      "message_id=#{job.arguments.second&.dig('id') || job.arguments.second&.dig(:id)}: #{error.message}"
    )
  end

  def perform(inbox_id, status_params, attempt = 1)
    inbox = Inbox.find_by(id: inbox_id)
    return if inbox.blank?

    status = status_params.with_indifferent_access
    return if skip_deferred_status?(inbox, status)

    unless inbox.messages.exists?(source_id: status[:id])
      return retry_go_receipt(inbox, status, attempt) if evolution_go?(inbox)

      return reschedule_or_drop(inbox_id, status_params, attempt, status[:id])
    end

    Whatsapp::IncomingMessageService.new(
      inbox: inbox,
      params: { statuses: [status] }
    ).perform
    return unless evolution_go?(inbox)

    Custom::Whatsapp::EvolutionGo::EventDiagnostics.record(inbox.channel, :receipt, :resolved, attempt: attempt, status: status)
  end

  private

  def evolution_go?(inbox)
    inbox.channel.is_a?(Channel::Whatsapp) && inbox.channel.provider == 'evolution_go'
  end

  def retry_go_receipt(inbox, status, attempt)
    channel = inbox.channel
    kind = status[:chat_kind] || Custom::Whatsapp::EvolutionGo::ChatFilter.kind(status[:remoteJid] || status.dig(:key, :remoteJid))
    reason = Custom::Whatsapp::EvolutionGo::ChatFilter.ignored_reason(kind, channel.provider_config)
    diagnostics = Custom::Whatsapp::EvolutionGo::EventDiagnostics
    return diagnostics.record(channel, :receipt, reason, status: status) if reason

    return diagnostics.record(channel, :receipt, :message_not_found, attempt: attempt, status: status) if attempt >= MAX_ATTEMPTS

    self.class.set(wait: DEFER_WAIT).perform_later(inbox.id, status.to_h, attempt + 1)
    diagnostics.record(channel, :receipt, :retry, attempt: attempt + 1, status: status)
  end

  def skip_deferred_status?(inbox, status)
    channel = inbox.channel
    return false unless channel.is_a?(Channel::Whatsapp) && channel.provider == 'evolution'

    remote_jid = status[:remoteJid].presence || status.dig(:key, :remoteJid)
    return false if remote_jid.blank?

    Custom::Whatsapp::Evolution::RemoteJidFilter.skip_remote_jid?(
      remote_jid,
      channel.provider_config || {}
    )
  end

  def reschedule_or_drop(inbox_id, status_params, attempt, source_id)
    if attempt < MAX_ATTEMPTS
      self.class.set(wait: DEFER_WAIT).perform_later(inbox_id, status_params, attempt + 1)
      Rails.logger.info(
        "[EVOLUTION] status update deferred source_id=#{source_id} attempt=#{attempt}/#{MAX_ATTEMPTS}"
      )
      return
    end

    Rails.logger.warn(
      "[EVOLUTION] deferred status dropped inbox=#{inbox_id} message_id=#{source_id}: " \
      "message not found after #{MAX_ATTEMPTS} attempts"
    )
  end
end
