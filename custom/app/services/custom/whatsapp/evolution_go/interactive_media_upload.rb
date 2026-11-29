# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::InteractiveMediaUpload
  LIMITS = { 'image/jpeg' => 5, 'image/png' => 5, 'video/mp4' => 16 }.freeze

  def initialize(conversation:, file:)
    @conversation = conversation
    @file = file
  end

  def perform
    raise Custom::Whatsapp::EvolutionGo::ApiError, 'Media file is required' unless @file.is_a?(ActionDispatch::Http::UploadedFile)

    content_type = Marcel::MimeType.for(@file.tempfile)
    limit = LIMITS[content_type]
    installation_limit = GlobalConfigService.load('MAXIMUM_FILE_UPLOAD_SIZE', 40).to_i
    installation_limit = 40 unless installation_limit.positive?
    unless limit && @file.size.positive? && @file.size <= [limit, installation_limit].min.megabytes
      raise Custom::Whatsapp::EvolutionGo::ApiError, 'Unsupported media type or size'
    end

    blob = ActiveStorage::Blob.create_and_upload!(io: @file.tempfile, filename: @file.original_filename, content_type: content_type)
    @conversation.evolution_go_interactive_media.attach(blob)
    blob
  end
end
