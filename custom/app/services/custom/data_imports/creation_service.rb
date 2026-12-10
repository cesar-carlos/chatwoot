module Custom::DataImports::CreationService
  private

  def validate_source
    Custom::DataImports::ContactLabel.validate_params!(@account, @source_params, import_types)
    super
  end

  def attributes(totals)
    result = super
    result[:source_metadata] = result[:source_metadata].merge(file_format: 'data7') if @source_params[:file_format] == 'data7'
    labels = Custom::DataImports::ContactLabel.validate_params!(@account, @source_params, import_types)
    if labels.any?
      configs = labels.map { |label| { id: label.id, title: label.title } }
      result[:source_metadata] = result[:source_metadata].merge(contact_labels: configs, contact_label: configs.first)
    end
    result
  end
end
