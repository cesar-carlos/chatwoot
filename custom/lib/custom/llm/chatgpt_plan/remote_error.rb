class Custom::Llm::ChatgptPlan::RemoteError < Custom::Llm::ChatgptPlan::Unavailable
  attr_reader :code, :status

  def initialize(status, code)
    @status = status.to_i
    @code = code
    super("ChatGPT request failed (#{@status})")
  end

  def invalid_session?
    %w[invalid_grant invalid_refresh_token token_expired refresh_token_expired refresh_token_invalidated refresh_token_reused
       subscription_sharing_invalid_user].include?(code)
  end
end
