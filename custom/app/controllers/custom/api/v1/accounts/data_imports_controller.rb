module Custom::Api::V1::Accounts::DataImportsController
  private

  def validate_contact_label_for_resume
    Custom::DataImports::ContactLabel.new(@data_import).with_labels { nil }
  rescue Custom::DataImports::ContactLabel::Unavailable => e
    render_source_validation_error(e.message)
  end
end
