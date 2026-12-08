class Custom::MediaLibraryUploadService
  pattr_initialize [:account!, :upload!, :content_type!]

  def perform
    blob = ActiveStorage::Blob.build_after_unfurling(
      io: upload.tempfile, filename: ActiveStorage::Filename.new(upload.original_filename).sanitized.first(200),
      content_type: content_type, identify: false
    )
    blob.save!
    begin
      upload_blob(blob)
      item = account.media_library_items.new
      item.file.attach(blob)
      item.save!
      item
    rescue StandardError
      blob.purge_later unless blob.attachments.exists?
      raise
    end
  end

  private

  def upload_blob(blob)
    blob.upload_without_unfurling(upload.tempfile)
  rescue StandardError => e
    Rails.logger.warn("Media library storage upload failed (#{e.class})")
    raise ActiveStorage::Error, 'Media library storage upload failed'
  end
end
