# frozen_string_literal: true

# Album headers and HD companions describe other messages. Only the original
# image goes through the conversation, notification and automation pipeline.
class Custom::Whatsapp::EvolutionGo::MediaAssociation
  HD_IMAGE_TYPES = %w[10 HD_IMAGE_DUAL_UPLOAD].freeze

  def initialize(key, body)
    @key = key.with_indifferent_access
    @body = body.with_indifferent_access
    context = @body[:messageContextInfo]
    @association = context[:messageAssociation] if context.is_a?(Hash)
  end

  def control_event?
    (@body[:albumMessage].is_a?(Hash) && @body.except(:albumMessage, :messageContextInfo, :base64).empty?) || hd_image?
  end

  def enqueue_upgrade(channel)
    return unless hd_image?

    source_id = parent_source_id
    image = child_image
    return unless source_id.is_a?(String) && source_id.present? && image.present?
    return if ActiveModel::Type::Boolean.new.cast(@key[:fromMe])

    Custom::Whatsapp::EvolutionGo::HdImageJob.perform_later(channel.id, source_id, @key.deep_stringify_keys, image.deep_stringify_keys)
  end

  private

  def parent_source_id
    parent = @association[:parentMessageKey]
    parent[:ID] || parent[:id] if parent.is_a?(Hash)
  end

  def hd_image?
    @body[:associatedChildMessage].is_a?(Hash) && @association.is_a?(Hash) &&
      HD_IMAGE_TYPES.include?(@association[:associationType].to_s)
  end

  def child_image
    child = @body[:associatedChildMessage][:message]
    return unless child.is_a?(Hash)

    image = child[:imageMessage]
    return unless image.is_a?(Hash) && image[:fileSHA256].present?

    image.slice(:URL, :url, :directPath, :mediaKey, :fileSHA256, :fileEncSHA256, :fileLength, :mimetype, :width, :height)
  end
end
