class Custom::DataImports::Data7::Results
  PAGE_SIZE = 50
  FILTERS = %w[all imported failed skipped pending warnings unprocessed].freeze
  HEADERS = %w[row_number line_start line_end status outcome contact_id duplicate_of name phone email warnings error].freeze

  def initialize(data_import, params = {})
    @data_import = data_import
    @filter = params[:result] || 'all'
    value = params[:page] || '1'
    raise ArgumentError, 'Invalid result filter.' unless FILTERS.include?(@filter)
    raise ArgumentError, 'Invalid page.' unless value.is_a?(String) && value.match?(/\A[1-9]\d{0,6}\z/)

    @page = value.to_i
  end

  def page
    scope = filtered
    { rows: scope.order(:id).offset((@page - 1) * PAGE_SIZE).limit(PAGE_SIZE).map { |item| serialize(item) },
      total: scope.count, page: @page, per_page: PAGE_SIZE }
  end

  def csv
    CSVSafe.generate do |csv|
      csv << HEADERS
      filtered.find_each do |item|
        row = serialize(item)
        csv << HEADERS.map { |key| key == 'warnings' ? row[key].join('; ') : row[key] }
      end
    end
  end

  private

  def filtered
    scope = @data_import.items
    case @filter
    when 'all' then scope
    when 'warnings' then scope.where("jsonb_array_length(COALESCE(metadata->'warnings', '[]'::jsonb)) > 0")
    when 'unprocessed' then scope.where("metadata ->> 'unprocessed' = 'true'")
    else scope.where(status: @filter)
    end
  end

  def serialize(item)
    metadata = item.metadata
    fields = metadata.fetch('fields', {})
    original = metadata.fetch('original_fields', {})
    metadata.slice('row_number', 'line_start', 'line_end', 'duplicate_of').merge(
      'status' => metadata['unprocessed'] ? 'unprocessed' : item.status, 'outcome' => metadata['outcome'],
      'contact_id' => item.chatwoot_record_id, 'name' => fields['name'] || original['NomeCliente'],
      'phone' => fields['phone_number'] || original['Celular'], 'email' => fields['email'] || original['EMail'],
      'warnings' => Array(metadata['warnings']), 'error' => item.last_error_message || metadata['row_error']
    )
  end
end
