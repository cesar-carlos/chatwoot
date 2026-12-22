# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::HdImageJob < ApplicationJob
  queue_as :default
  self.log_arguments = false

  # The companion webhook can beat both the original transaction and its media job.
  retry_on Custom::Whatsapp::EvolutionGo::HdImageUpgrade::Pending, Custom::Whatsapp::EvolutionGo::ApiError,
           wait: :polynomially_longer, attempts: 5 do |job, error|
    Rails.logger.warn("[EVOLUTION_GO] HD unavailable channel=#{job.arguments.first} reason=#{error.class}")
  end

  def perform(channel_id, source_id, key, image)
    channel = Channel::Whatsapp.find_by(id: channel_id, provider: 'evolution_go')
    return unless channel

    Custom::Whatsapp::EvolutionGo::HdImageUpgrade.new(channel: channel, source_id: source_id, key: key, image: image).perform
  end
end
