# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::PollResultsSyncJob < ApplicationJob
  queue_as :default
  retry_on Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending,
           Custom::Whatsapp::EvolutionGo::ApiError, wait: 5.seconds, attempts: 3 do |job, error|
    Rails.logger.warn("[EVOLUTION_GO] poll sync exhausted channel=#{job.arguments[0]} message=#{job.arguments[1]} error=#{error.class.name}")
  end

  def perform(channel_id, message_id, expected_vote = nil)
    channel = Channel::Whatsapp.find_by(id: channel_id, provider: 'evolution_go')
    return unless channel&.account&.active?

    message = channel.inbox.messages.find_by(id: message_id)
    return unless message

    Custom::Whatsapp::EvolutionGo::PollResultsSync.new(message: message).perform(expected_vote: expected_vote)
  end
end
