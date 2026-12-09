class Custom::DataImports::ContactLabel
  class Unavailable < CustomExceptions::DataImport::InvalidCsvError; end

  def self.validate!(account, label_id, import_types)
    return if label_id.nil?

    valid_id = (label_id.is_a?(Integer) || label_id.is_a?(String)) && label_id.to_s.match?(/\A[1-9]\d*\z/)
    raise ArgumentError, 'Select a valid label for a contact import.' unless valid_id && import_types.include?('contacts')

    account.labels.find_by(id: label_id) || raise(ArgumentError, 'The selected label is unavailable.')
  end

  def initialize(data_import)
    @data_import = data_import
  end

  def with_label
    config = @data_import&.source_metadata&.dig('contact_label')
    return yield(nil) if config.blank? || @data_import.import_types.exclude?('contacts')

    Label.transaction do
      label = @data_import.account.labels.lock.find_by(id: config.fetch('id'))
      raise Unavailable, 'The selected import label was deleted. Create a new import with an available label.' unless label

      yield label
    end
  end

  def self.describe(data_import)
    config = data_import.source_metadata['contact_label']
    return if config.blank?

    label = data_import.account.labels.find_by(id: config['id'])
    { id: config['id'], original_title: config['title'], title: label&.title, deleted: label.nil? }
  end
end
