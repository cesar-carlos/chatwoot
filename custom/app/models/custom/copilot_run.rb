module Custom::CopilotRun
  def ensure_can_continue!(credits: true)
    super(credits: credits && !Custom::Llm::AccountCredential.using_account_hook?(account))
  end
end
