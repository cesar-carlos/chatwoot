class Api::V1::Widget::LabelsController < Api::V1::Widget::BaseController
  def create
    if conversation.present? && label_defined_in_account?
      # FORK: coordinate with dashboard and automation edits.
      conversation.add_labels(permitted_params[:label])
    end

    head :no_content
  end

  def destroy
    if conversation.present?
      # FORK: remove only this label under the shared lock.
      conversation.remove_labels(permitted_params[:id])
    end

    head :no_content
  end

  private

  def label_defined_in_account?
    label = @current_account.labels&.find_by(title: permitted_params[:label])
    label.present?
  end

  def permitted_params
    params.permit(:id, :label, :website_token)
  end
end
