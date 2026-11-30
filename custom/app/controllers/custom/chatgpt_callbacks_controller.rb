class Custom::ChatgptCallbacksController < ApplicationController
  def show
    response.headers['Referrer-Policy'] = 'no-referrer'
    response.headers['Cache-Control'] = 'no-store'
    complete
    redirect_to result_path('connected')
  rescue Custom::Llm::ChatgptPlan::Unavailable, Custom::Llm::ChatgptPlan::InvalidResponse, JSON::ParserError, KeyError, ActiveRecord::RecordNotFound,
         ArgumentError
    redirect_to result_path('failed')
  ensure
    cookies.delete(:chatgpt_authorization, secure: true, same_site: :lax)
  end

  private

  def complete
    binding = JSON.parse(cookies.encrypted[:chatgpt_authorization].to_s, symbolize_names: true)
    @return_account_id = binding.fetch(:account_id)
    config = Custom::Llm::ChatgptPlan::Configuration.new
    config.ensure_ready!
    transaction = authorization(config).consume(state: params[:state], binding: binding)
    membership = AccountUser.find_by!(account_id: binding.fetch(:account_id), user_id: binding.fetch(:user_id))
    Custom::ChatgptConnectionService.new(membership).connect(code: authorization_code, transaction: transaction)
  end

  def result_path(status)
    path = @return_account_id.is_a?(Integer) ? "/app/accounts/#{@return_account_id}/profile/settings" : '/app'
    "#{path}?chatgpt_connection=#{status}"
  end

  def authorization_code
    raise ArgumentError if params[:error].present? || !params[:code].is_a?(String) || params[:code].blank?

    params[:code]
  end

  def authorization(config)
    Custom::Llm::ChatgptPlan::Authorization.new(client_id: config.client_id, redirect_uri: config.redirect_uri, scopes: config.scopes,
                                                store: Custom::Llm::ChatgptPlan::RedisTransactions.new)
  end
end
