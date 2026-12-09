module Custom::DataImports::CreationService
  private

  def validate_source
    Custom::DataImports::ContactLabel.validate!(@account, @source_params[:contact_label_id], import_types)
    super
  end

  def attributes(totals)
    result = super
    result[:source_metadata] = result[:source_metadata].merge(file_format: 'data7') if @source_params[:file_format] == 'data7'
    label = Custom::DataImports::ContactLabel.validate!(@account, @source_params[:contact_label_id], import_types)
    result[:source_metadata] = result[:source_metadata].merge(contact_label: { id: label.id, title: label.title }) if label
    result
  end
end
