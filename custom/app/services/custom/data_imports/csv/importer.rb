module Custom::DataImports::Csv::Importer
  private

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

    outcomes = @data_import.items.imported.where("metadata ->> 'outcome' = ?", 'unchanged').count
    warnings = Hash.new(0)
    @data_import.items.find_each { |item| Array(item.metadata['warnings']).each { |warning| warnings[warning] += 1 } }
    result['contacts']['unchanged'] = outcomes
    result['data7'] = { 'groups' => @data_import.source_metadata['data7_groups'], 'warnings' => warnings }
    result
  end
end
