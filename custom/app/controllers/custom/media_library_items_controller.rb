class Custom::MediaLibraryItemsController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?

  def index
    input = list_params
    return invalid_input unless input

    items = Custom::MediaLibrarySearch.new(Current.account, input).scope
    page = input.fetch(:page, '1').to_i
    render json: { items: items.with_attached_file.order(id: :desc).limit(25).offset((page - 1) * 25).map { |item| serialize(item) },
                   total: items.count, page: page }
  end

  def create
    upload = params.permit(:file)[:file]
    return invalid_input unless upload.is_a?(ActionDispatch::Http::UploadedFile)

    type = Marcel::MimeType.for(upload.tempfile)
    return invalid_input unless valid_upload?(upload, type) && compatible_upload?(type)

    item = Custom::MediaLibraryUploadService.new(account: Current.account, upload: upload, content_type: type).perform
    render json: serialize(item), status: :created
  rescue ActiveStorage::Error
    render json: { error: I18n.t('media_library.storage_unavailable') }, status: :service_unavailable
  end

  def destroy
    Current.account.media_library_items.find(params[:id]).destroy!
    head :no_content
  end

  private

  def list_params
    return if %i[page query format_filter].any? { |key| params.key?(key) && !params[key].is_a?(String) }

    input = params.permit(:page, :query, :format_filter)
    return unless input.fetch(:page, '1').match?(/\A[1-9]\d{0,5}\z/) && input[:query].to_s.length <= 200
    return unless [nil, '', 'IMAGE', 'DOCUMENT'].include?(input[:format_filter])

    input
  end

  def valid_upload?(upload, type)
    limit = MediaLibraryItem::IMAGE_TYPES.include?(type) ? MediaLibraryItem::IMAGE_LIMIT : MediaLibraryItem::DOCUMENT_LIMIT
    MediaLibraryItem::CONTENT_TYPES.include?(type) && upload.size.positive? && upload.size <= limit
  end

  def compatible_upload?(type)
    return true unless params.key?(:format_filter)

    format = params.permit(:format_filter)[:format_filter]
    Custom::MediaLibrarySearch::TEMPLATE_TYPES.fetch(format, []).include?(type)
  end

  def invalid_input
    render json: { error: I18n.t('media_library.invalid_input') }, status: :unprocessable_entity
  end

  def serialize(item)
    { id: item.id, filename: item.file.filename.to_s, content_type: item.file.content_type, byte_size: item.file.byte_size,
      campaign_format: item.campaign_format, created_at: item.created_at,
      public_url: Rails.application.routes.url_helpers.public_media_library_url(token: item.public_token, filename: item.file.filename.to_s) }
  end
end
