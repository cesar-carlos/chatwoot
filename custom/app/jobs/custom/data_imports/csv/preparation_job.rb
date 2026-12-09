module Custom::DataImports::Csv::PreparationJob
  private

  def prepare_file
    return super unless @data_import.source_metadata['file_format'] == 'data7'

    Custom::DataImports::Data7::Preparation.new(@data_import, @run_state).perform
  end
end
