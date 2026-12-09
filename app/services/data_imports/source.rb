class DataImports::Source
  PROVIDERS = {
    'csv' => 'DataImports::Csv::Source',
    'freshdesk' => 'DataImports::Freshdesk::Source',
    'intercom' => 'DataImports::Intercom::Source'
  }.freeze

  def self.for(data_import)
    source_class(data_import.source_provider).new(
      access_token: data_import.access_token,
      source_metadata: data_import.source_metadata
    )
  end

  def self.source_class(provider)
    PROVIDERS.fetch(provider.to_s) { raise ArgumentError, 'Unsupported import source.' }.constantize
  end

  def self.supported?(provider)
    PROVIDERS.key?(provider.to_s)
  end

  def self.import_types(provider)
    provider == 'csv' ? ['contacts'] : DataImports::Importer::DEFAULT_IMPORT_TYPES
  end

  def self.validate_source(provider, params, import_types)
    # FORK: Data7 only specializes the CSV source.
    validate_file_format(provider, params)
    supported_types = self.import_types(provider)
    unless import_types.is_a?(Array) && import_types.any? && (import_types - supported_types).empty? && import_types.uniq == import_types
      raise ArgumentError, invalid_types_message(import_types, supported_types)
    end

    return DataImports::Csv::UploadValidator.new(params[:import_file]).perform if provider == 'csv'

    source_class(provider).credentials_validator(source_params: params, import_types: import_types).perform
  end

  # FORK: Keep specialized CSV metadata out of remote source contracts.
  def self.validate_file_format(provider, params)
    return unless params.key?(:file_format)
    return if provider == 'csv' && params[:file_format] == 'data7'

    raise ArgumentError, 'Unsupported import file format.'
  end
  private_class_method :validate_file_format

  def self.invalid_types_message(import_types, supported_types)
    invalid_types = import_types.is_a?(Array) ? import_types - supported_types : []
    invalid_types.any? ? "Unsupported import types: #{invalid_types.join(', ')}" : 'Unsupported import types.'
  end
  private_class_method :invalid_types_message
end
