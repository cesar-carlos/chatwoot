class MediaLibraryItem < ApplicationRecord
  belongs_to :account
  has_one_attached :file
  has_secure_token :public_token, length: 32

  IMAGE_TYPES = %w[image/jpeg image/png image/webp].freeze
  CONTENT_TYPES = (IMAGE_TYPES + ['application/pdf']).freeze
  IMAGE_LIMIT = 5.megabytes
  DOCUMENT_LIMIT = 20.megabytes

  validates :file, presence: true
  validate :supported_file

  def campaign_format
    return 'DOCUMENT' if file.content_type == 'application/pdf'
    return 'IMAGE' if %w[image/jpeg image/png].include?(file.content_type)

    nil
  end

  private

  def supported_file
    return unless file.attached?

    errors.add(:file, :invalid) unless CONTENT_TYPES.include?(file.content_type)
    limit = IMAGE_TYPES.include?(file.content_type) ? IMAGE_LIMIT : DOCUMENT_LIMIT
    errors.add(:file, :invalid) unless file.byte_size.positive? && file.byte_size <= limit
  end
end
