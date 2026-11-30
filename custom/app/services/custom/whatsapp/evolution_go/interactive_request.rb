# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::InteractiveRequest
  def self.validate!(conversation:, params:, attributes:, private_message:, message_type:)
    key = Custom::Whatsapp::EvolutionGo::InteractiveMessage::ATTRIBUTE
    attributes = attributes.with_indifferent_access
    return unless attributes.key?(key)

    validate_channel!(conversation.inbox.channel)
    validate_message!(params, private_message, message_type)
    validate_attachments!(params, attributes)
    Custom::Whatsapp::EvolutionGo::InteractiveMessage.new(content: params[:content], data: attributes[key]).validate!
  end

  def self.validate_channel!(channel)
    return if channel.is_a?(Channel::Whatsapp) && channel.provider == 'evolution_go'

    raise Custom::Whatsapp::EvolutionGo::ApiError, 'Interactive messages require an Evolution Go inbox'
  end

  def self.validate_message!(params, private_message, message_type)
    content_type = params[:content_type].presence || 'text'
    return if !private_message && message_type.to_s == 'outgoing' && content_type == 'text'

    raise Custom::Whatsapp::EvolutionGo::ApiError, 'Interactive messages must be public outgoing text messages'
  end

  def self.validate_attachments!(params, attributes)
    attachment_keys = %i[attachments attachment_ids forwarded_attachment_ids shared_contact_id]
    return unless attachment_keys.any? { |key| params[key].present? } || attributes[:forwarded_message_id].present?

    raise Custom::Whatsapp::EvolutionGo::ApiError, 'Interactive messages cannot include attachments or forwarded messages'
  end

  private_class_method :validate_channel!, :validate_message!, :validate_attachments!
end
