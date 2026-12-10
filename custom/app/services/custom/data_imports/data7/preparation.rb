class Custom::DataImports::Data7::Preparation
  def initialize(data_import, run_state)
    @data_import = data_import
    @run_state = run_state
  end

  def perform
    rows, groups = read_rows
    # Stage row outcomes only after file-level validation completes.
    rows.each_slice(1000) do |batch|
      return false unless @run_state.with_lock do
        # rubocop:disable Rails/SkipsModelValidations
        @data_import.items.insert_all(batch.map { |row| attributes(row) }, unique_by: :idx_data_import_items_on_import_and_source)
        # rubocop:enable Rails/SkipsModelValidations
        true
      end
    end
    finish_preparation(rows.length, groups.length)
  end

  private

  def read_rows
    rows = []
    groups = {}
    Custom::DataImports::Data7::Reader.new(@data_import.import_file).each do |original, number, warnings, row_error, location|
      row = { fields: {}, original_fields: original, row_number: number, warnings: [] }.merge(location || {})
      if row_error
        row[:row_error] = row_error
      else
        normalize_row(row, groups)
      end
      row[:warnings].concat(Array(warnings))
      rows << row
    end
    [rows, groups]
  end

  def normalize_row(row, groups)
    fields, warnings = Custom::DataImports::Data7::Normalizer.call(row[:original_fields])
    row[:fields] = fields
    row[:warnings] = warnings
    first = groups[fields['phone_number']]
    if first
      row[:duplicate_of] = first[:row_number]
      merge_fields(first, row)
    else
      groups[fields['phone_number']] = row
    end
  rescue CustomExceptions::DataImport::InvalidCsvError => e
    row[:row_error] = e.message
  end

  def finish_preparation(total, groups)
    @run_state.with_lock do
      @data_import.update!(total_records: total,
                           source_metadata: @data_import.source_metadata.merge('headers' => Custom::DataImports::Data7::Reader::HEADERS,
                                                                               'data7_groups' => groups),
                           cursor: @data_import.cursor.merge('preparation' => { 'completed' => true }),
                           stats: @data_import.stats.deep_merge('contacts' => { 'total' => total }))
    end
  end

  def merge_fields(first, row)
    %w[name email country].each do |field|
      value = row[:fields][field]
      if first[:fields][field].blank?
        first[:fields][field] = value
      elsif value.present? && first[:fields][field] != value
        row[:warnings] << "#{field}_conflict"
      end
    end
  end

  def attributes(row)
    { data_import_id: @data_import.id, source_provider: 'csv', source_object_type: 'contact',
      source_object_id: "row:#{row[:row_number]}", metadata: row,
      status: DataImportItem.statuses[row[:duplicate_of] ? :skipped : :pending] }
  end
end
