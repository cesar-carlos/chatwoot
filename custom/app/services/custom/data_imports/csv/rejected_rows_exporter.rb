module Custom::DataImports::Csv::RejectedRowsExporter
  def perform
    return super unless @data_import.source_metadata['file_format'] == 'data7'
    return if @data_import.items.failed.none?

    headers = Custom::DataImports::Data7::Reader::HEADERS
    Tempfile.create(['data7-rejected', '.csv']) do |file|
      file.write(DataImports::Csv::RejectedRowsFormat.generate_headers(headers + %w[row_number line_start line_end errors]))
      @data_import.items.failed.find_each do |item|
        file.write(DataImports::Csv::RejectedRowsFormat.generate_line(rejected_values(item, headers)))
      end
      upload_file(file)
    end
  end

  private

  def rejected_values(item, headers)
    fields = item.metadata.fetch('original_fields')
    headers.map { |header| fields[header] } +
      %w[row_number line_start line_end].map { |key| item.metadata[key].to_s } + [item.last_error_message]
  end
end
