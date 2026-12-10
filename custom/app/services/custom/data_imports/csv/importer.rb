module Custom::DataImports::Csv::Importer
  def finish!
    return super unless @data_import.source_metadata['file_format'] == 'data7'

    @run_state.with_lock do
      next if @data_import.items.pending.exists?

      Custom::DataImports::Data7::GroupResults.new(@data_import).perform
    end
    super
  end

  private

  def process_item(item)
    return super unless @data_import.source_metadata['file_format'] == 'data7' && item.metadata['duplicate_of']

    @run_state.with_lock do
      item.reload
      item.update!(status: :skipped, last_error_code: nil, last_error_message: nil) if item.pending?
      true
    end
  end

  def write_contact(item)
    return super unless @data_import.source_metadata['file_format'] == 'data7'
    raise CustomExceptions::DataImport::InvalidCsvError, item.metadata['row_error'] if item.metadata['row_error']

    writer = Custom::DataImports::Data7::ContactWriter.new(@data_import.account, item.metadata.fetch('fields'), data_import: @data_import)
    result = writer.perform
    item.metadata = item.metadata.merge('warnings' => (Array(item.metadata['warnings']) + writer.warnings).uniq)
    result
  end

  def stats
    result = super
    return result unless @data_import.source_metadata['file_format'] == 'data7'

    result['contacts']['unchanged'] = @data_import.items.imported.where("metadata ->> 'outcome' = ?", 'unchanged').count
    result['errors']['count'] = result.dig('contacts', 'failed') + @data_import.import_errors.non_skip_logs.where(data_import_item_id: nil).count
    result['data7_unprocessed'] = @data_import.items.where("metadata ->> 'unprocessed' = 'true'").count
    result['data7'] = { 'groups' => @data_import.source_metadata['data7_groups'], 'warnings' => warning_counts }
    result
  end

  def warning_counts
    warnings = Hash.new(0)
    @data_import.items.find_each { |item| Array(item.metadata['warnings']).each { |warning| warnings[warning] += 1 } }
    warnings
  end
end
