class Custom::MediaLibrarySearch
  TEMPLATE_TYPES = { 'IMAGE' => %w[image/jpeg image/png], 'DOCUMENT' => ['application/pdf'] }.freeze

  def initialize(account, filters)
    @account = account
    @filters = filters
  end

  def scope
    items = @account.media_library_items.joins(file_attachment: :blob)
    if @filters[:query].present?
      items = items.where('active_storage_blobs.filename ILIKE ?', "%#{MediaLibraryItem.sanitize_sql_like(@filters[:query])}%")
    end
    types = TEMPLATE_TYPES[@filters[:format_filter]]
    types ? items.where(active_storage_blobs: { content_type: types }) : items
  end
end
