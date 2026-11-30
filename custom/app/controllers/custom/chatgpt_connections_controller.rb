class Custom::ChatgptConnectionsController < Api::V1::Accounts::BaseController
  before_action :require_member
  rescue_from Custom::Llm::ChatgptPlan::Unavailable, Custom::Llm::ChatgptPlan::InvalidResponse, with: :unavailable
  rescue_from ArgumentError, with: :invalid_input

  def show
    render json: service.status
  end

  def create
    service.ensure_allowed!
    binding = { account_id: Current.account.id, user_id: Current.user.id, session_id: SecureRandom.hex(32) }
    cookies.encrypted[:chatgpt_authorization] =
      { value: binding.to_json, httponly: true, secure: true, same_site: :lax, expires: 10.minutes.from_now }
    render json: { url: authorization.start(binding: binding) }
  end

  def update
    service.select(**connection_params)
    render json: service.status
  end

  def destroy
    render json: service.disconnect
  end

  def models
    render json: { models: service.models }
  end

  def pilot
    check_admin_authorization?
    render json: { user_ids: Array(Current.account.custom_attributes['chatgpt_pilot_user_ids']),
                   members: Current.account.users.pluck(:id, :name).map { |id, name| { id: id, name: name } } }
  end

  def update_pilot
    check_admin_authorization?
    ids = params[:user_ids]
    raise ArgumentError unless ids.is_a?(Array) && ids.all?(Integer) && ids.size <= 500
    raise ArgumentError unless (ids - Current.account.account_users.pluck(:user_id)).empty?

    Current.account.with_lock do
      Current.account.update!(custom_attributes: Current.account.custom_attributes.merge('chatgpt_pilot_user_ids' => ids.uniq))
    end
    pilot
  end

  private

  def connection_params
    input = params.permit(:provider, :model)
    raise ArgumentError unless input[:provider].is_a?(String) && (input[:model].nil? || input[:model].is_a?(String))

    { provider: input[:provider], model: input[:model], preferences: preferences_params }
  end

  def preferences_params
    return unless params.key?(:preferences)
    raise ArgumentError unless params[:preferences].is_a?(ActionController::Parameters)

    preferences = params[:preferences].permit(:allow_api_dependencies, :include_attachments).to_h
    raise ArgumentError if preferences.values.any? { |value| [true, false].exclude?(value) }

    preferences
  end

  def require_member
    raise Pundit::NotAuthorizedError unless Current.user && Current.account_user
  end

  def service
    @service ||= Custom::ChatgptConnectionService.new(Current.account_user)
  end

  def authorization
    config = Custom::Llm::ChatgptPlan::Configuration.new
    Custom::Llm::ChatgptPlan::Authorization.new(client_id: config.client_id, redirect_uri: config.redirect_uri, scopes: config.scopes,
                                                store: Custom::Llm::ChatgptPlan::RedisTransactions.new)
  end

  def unavailable
    render json: { error: I18n.t('chatgpt_connection.unavailable') }, status: :unprocessable_content
  end

  def invalid_input
    render json: { error: I18n.t('chatgpt_connection.invalid_input') }, status: :unprocessable_content
  end
end
