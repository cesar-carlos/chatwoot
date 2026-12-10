module Custom::Api::V1::Accounts::DataImportsController
  def row_results
    return head :not_found unless @data_import.source_metadata['file_format'] == 'data7'

    return head :gone if @data_import.source_metadata['artifacts_expired_at'].present?

    report = Custom::DataImports::Data7::Results.new(@data_import, report_params)
    if request.format.csv?
      send_data report.csv, filename: "data7-#{@data_import.id}-results.csv", type: 'text/csv'
    else
      render json: report.page
    end
  rescue ArgumentError => e
    render_source_validation_error(e.message)
  end

  private

  def report_params
    raise ArgumentError, 'Invalid report parameters.' if %i[page result].any? { |key| params.key?(key) && !params[key].is_a?(String) }

    params.permit(:page, :result)
  end

  def check_authorization
    if action_name == 'row_results'
      set_data_import
      return authorize(@data_import, :show?)
    end

    super
  end

  def validate_contact_label_for_resume
    Custom::DataImports::ContactLabel.new(@data_import).with_labels { nil }
  rescue Custom::DataImports::ContactLabel::Unavailable => e
    render_source_validation_error(e.message)
  end
end
