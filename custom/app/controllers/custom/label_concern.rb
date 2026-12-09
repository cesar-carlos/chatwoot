module Custom::LabelConcern
  def create
    return super unless params.key?(:label_changes)

    changes = params[:label_changes]
    unless valid_label_changes?(changes)
      return render json: { error: 'label_changes must contain add/remove arrays of label titles' }, status: :unprocessable_entity
    end

    changes = params.permit(label_changes: { add: [], remove: [] })[:label_changes]
    model.change_labels(add: changes[:add] || [], remove: changes[:remove] || [])
    @labels = model.label_list
  end

  private

  def valid_label_changes?(changes)
    return false if params.key?(:labels) || !changes.is_a?(ActionController::Parameters)
    return false if changes.keys.empty? || (changes.keys - %w[add remove]).any?

    changes.values.all? { |values| valid_label_titles?(values) }
  end

  def valid_label_titles?(values)
    values.is_a?(Array) && values.all? { |value| value.is_a?(String) && value.present? }
  end
end
