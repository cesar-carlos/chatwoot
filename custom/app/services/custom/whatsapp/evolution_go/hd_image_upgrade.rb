# frozen_string_literal: true

require 'vips'

class Custom::Whatsapp::EvolutionGo::HdImageUpgrade
  class Pending < StandardError; end

  pattr_initialize [:channel!, :source_id!, :key!, :image!]

  def perform
    @message = channel.inbox.messages.incoming.find_by(source_id: source_id)
    raise Pending unless @message&.content_attributes&.key?('evolution_go_media_envelope')
    return unless eligible?

    attachment = original_attachment
    return if attachment.meta.to_h['evolution_go_hd']

    upgrade(attachment)
  end

  private

  def original_attachment
    attachment = @message.attachments.find_by(file_type: :image)
    raise Pending unless attachment&.file&.attached?

    attachment
  end

  def eligible?
    attrs = @message.content_attributes
    return false if @message.private? || attrs['deleted']
    return false unless attrs.dig('evolution_go_media_envelope', 'message', 'imageMessage').is_a?(Hash)

    matching_sender?(attrs)
  end

  def matching_sender?(attrs)
    jid = Custom::Whatsapp::EvolutionGo::JidResolver.new(channel.provider_config).addressing_jid(key)
    return false if jid.blank? || jid != attrs['evolution_go_remote_jid']
    return true unless jid.end_with?('@g.us')

    key['participant'].present? && key['participant'] == attrs['evolution_go_participant_jid']
  end

  def upgrade(attachment)
    file = download
    unless valid_image?(file)
      Rails.logger.warn("[EVOLUTION_GO] invalid HD image message=#{@message.id}")
      return
    end

    # Upload before touching the existing file. Active Storage normally
    # uploads an IO after commit, too late to roll back a failed replacement.
    blob = ActiveStorage::Blob.create_and_upload!(io: file, filename: attachment.file.filename.to_s, content_type: image['mimetype'])
    replaced = replace(attachment, blob)
    @message.reload.send_update_event if replaced
  ensure
    file&.close!
    blob.purge_later if blob && !replaced && !blob.attachments.exists?
  end

  def download
    downloader = Custom::Whatsapp::EvolutionGo::MediaAttachmentService.new(
      channel: channel, message: @message, attachment_payload: { mimetype: image['mimetype'] }, message_type: 'image'
    )
    downloader.download_tempfile_from_api(message: { imageMessage: image })
  end

  def valid_image?(file)
    return false unless file && Digest::SHA256.file(file.path).base64digest == image['fileSHA256']
    return false unless %w[image/jpeg image/png image/webp].include?(Marcel::MimeType.for(Pathname.new(file.path)))

    original = @message.content_attributes.dig('evolution_go_media_envelope', 'message', 'imageMessage')
    width, height = Vips::Image.new_from_file(file.path, access: :sequential).size
    width * height > original['width'].to_i * original['height'].to_i
  rescue Vips::Error
    false
  end

  def replace(attachment, blob)
    @message.with_lock do
      next false unless eligible? && @message.source_id == source_id && @message.inbox_id == channel.inbox.id
      next false unless attachment.reload.message_id == @message.id && !attachment.meta&.dig('evolution_go_hd')

      attachment.update!(file: blob, meta: attachment.meta.to_h.merge('evolution_go_hd' => true))
    end
  end
end
