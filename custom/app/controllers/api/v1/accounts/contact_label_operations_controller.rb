class Api::V1::Accounts::ContactLabelOperationsController < Api::V1::Accounts::BaseController
  wrap_parameters format: []
  before_action :set_operation, only: [:show, :confirm, :resume]
  before_action :authorize_operation
  rescue_from ArgumentError, with: :invalid_request

  def index
    scope = ContactLabelOperation.where(account_id: Current.account.id)
    scope = scope.where(user_id: Current.user.id) unless Current.account_user.administrator?
    render json: scope.order(id: :desc).limit(20).map { |record| serialize(record) }
  end

  def show
    render json: serialize(@operation)
  end

  def create
    raw = request.request_parameters
    # Validate raw shape before strong parameters can silently discard malformed values.
    unknown = raw.keys - Custom::Contacts::LabelOperationRequest::KEYS
    raise ArgumentError, 'Unsupported operation parameters.' if unknown.any?
    raise ArgumentError, 'A contact selection is required.' unless raw['selection'].is_a?(Hash)

    permitted = params.permit(:operation, :source_label_id, :destination_label_id, selection: {}).to_h
    raise ArgumentError, 'Invalid operation parameters.' unless permitted.deep_stringify_keys == raw

    record = Custom::Contacts::LabelOperationRequest.new(account: Current.account, user: Current.user, params: permitted).create!
    render json: serialize(record), status: :accepted
  end

  def confirm
    Custom::Contacts::LabelOperationLifecycle.new(@operation).confirm!
    render json: serialize(@operation.reload)
  end

  def resume
    Custom::Contacts::LabelOperationLifecycle.new(@operation).resume!
    render json: serialize(@operation.reload)
  end

  private

  def set_operation
    @operation = ContactLabelOperation.where(account_id: Current.account.id).find(params[:id])
  end

  def authorize_operation
    authorize(@operation || ContactLabelOperation)
  end

  def serialize(record)
    counts = record.items.group(:status).count
    attributes = record.as_json(only: [:id, :user_id, :operation, :status, :selection, :label_snapshot, :expected_changes,
                                       :expires_at, :created_at, :completed_at, :error_code])
    failures = record.items.where(status: 'failed').order(:id).limit(20).pluck(:contact_id, :error_code)
    attributes.merge(counts: counts, total: counts.values.sum, stalled: record.stalled?, failures: failures)
  end

  def invalid_request(error)
    render json: { message: error.message }, status: :unprocessable_entity
  end
end
