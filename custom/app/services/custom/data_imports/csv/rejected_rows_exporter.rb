module Custom::DataImports::Csv::RejectedRowsExporter
  def perform
    return super unless @data_import.source_metadata['file_format'] == 'data7'
    return if @data_import.items.failed.none?

    headers = Custom::DataImports::Data7::Reader::HEADERS
    Tempfile.create(['data7-rejected', '.csv']) do |file|
      file.write(DataImports::Csv::RejectedRowsFormat.generate_headers(headers + %w[row_number errors]))
      @data_import.items.failed.find_each do |item|
        fields = item.metadata.fetch('original_fields')
        values = headers.map { |header| fields[header] } + [item.metadata['row_number'].to_s, item.last_error_message]
        file.write(DataImports::Csv::RejectedRowsFormat.generate_line(values))
      end
      upload_file(file)
    end
  end
end
