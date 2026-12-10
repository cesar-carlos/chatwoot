class Custom::DataImports::ContactLabel
  MAX_LABELS = 100

  class Unavailable < CustomExceptions::DataImport::InvalidCsvError; end

  def self.validate!(account, label_id, import_types)
    return if label_id.nil?

    valid_id = (label_id.is_a?(Integer) || label_id.is_a?(String)) && label_id.to_s.match?(/\A[1-9]\d*\z/)
    raise ArgumentError, 'Select a valid label for a contact import.' unless valid_id && import_types.include?('contacts')

    account.labels.find_by(id: label_id) || raise(ArgumentError, 'The selected label is unavailable.')
  end

  def self.validate_params!(account, params, import_types)
    return [validate!(account, params[:contact_label_id], import_types)].compact unless params.key?(:contact_label_ids)

    multiple_ids(params).map { |id| validate!(account, id, import_types) }.uniq(&:id)
  end

  def self.multiple_ids(params)
    raise ArgumentError, 'Use either contact_label_ids or contact_label_id.' if params[:contact_label_id].present?

    ids = params[:contact_label_ids]
    raise ArgumentError, 'Contact labels must be an array of up to 100 IDs.' unless ids.is_a?(Array) && ids.size <= MAX_LABELS
    raise ArgumentError, 'Select valid contact labels.' if ids.any?(&:nil?)

    ids
  end

  def self.configurations(data_import)
    metadata = data_import&.source_metadata || {}
    metadata['contact_labels'] || [metadata['contact_label']].compact
  end

  def initialize(data_import)
    @data_import = data_import
  end

  def with_label
    with_labels { |labels| yield labels.first }
  end

  def with_labels
    configs = self.class.configurations(@data_import)
    return yield([]) if configs.empty? || @data_import.import_types.exclude?('contacts')

    Label.transaction do
      ids = configs.pluck('id').uniq
      labels = @data_import.account.labels.where(id: ids).order(:id).lock.to_a
      raise Unavailable, 'A selected import label was deleted. Create a new import with available labels.' if labels.size != ids.size

      yield labels
    end
  end

  def self.describe_all(data_import)
    configs = configurations(data_import)
    labels = data_import.account.labels.where(id: configs.pluck('id')).index_by(&:id)
    configs.map do |config|
      label = labels[config['id']]
      { id: config['id'], original_title: config['title'], title: label&.title, deleted: label.nil? }
    end
  end

  def self.describe(data_import)
    describe_all(data_import).first
  end
end
