# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::MarkReadJob < ApplicationJob
  queue_as :default
  self.log_arguments = false

  def self.enqueue_once(channel, peer, ids)
    tracker = Custom::Whatsapp::EvolutionGo::MarkReadTracker.new(channel)
    reserved = tracker.reserve(ids.uniq)
    return if reserved.empty?

    job = perform_later(channel.id, peer, reserved, tracker.token)
    Rails.logger.warn "[EVOLUTION_GO] mark read enqueue failed channel=#{channel.id}" unless job
  ensure
    tracker.release(reserved) if reserved.present? && !job
  end

  def perform(channel_id, phone_number, source_ids, token = nil)
    channel = Channel::Whatsapp.find_by(id: channel_id, provider: 'evolution_go')
    return if channel.blank? || phone_number.blank?

    ids = Array.wrap(source_ids).compact_blank.uniq
    return if ids.empty?

    tracker = Custom::Whatsapp::EvolutionGo::MarkReadTracker.new(channel, token || job_id)
    # Jobs queued before the upgrade have no reservation.
    pending = token ? tracker.owned(ids) : tracker.reserve(ids)
    deliver(channel, phone_number, tracker, pending)
  rescue StandardError => e
    Rails.logger.warn "[EVOLUTION_GO] mark read failed channel=#{channel_id} error=#{e.class}"
  end

  private

  def deliver(channel, peer, tracker, pending)
    return if pending.empty?

    client = Custom::Whatsapp::EvolutionGo::ApiClient.for_channel(channel)
    until pending.empty?
      batch = pending.first(Custom::Whatsapp::EvolutionGo::MarkReadService::READ_BATCH_SIZE)
      response = client.mark_messages_read(number: peer, ids: batch)
      unless response.success?
        Rails.logger.warn "[EVOLUTION_GO] mark read failed channel=#{channel.id} status=#{response.code} count=#{batch.size}"
        break
      end

      tracker.accept(batch)
      pending.shift(batch.size)
    end
  ensure
    tracker.release(pending)
  end
end
