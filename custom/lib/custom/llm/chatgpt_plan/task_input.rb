class Custom::Llm::ChatgptPlan::TaskInput
  HISTORY_ROLES = %w[user assistant].freeze
  def self.valid?(action, params)
    return false if params.to_json.bytesize > Captain::BaseTaskService::TOKEN_LIMIT

    case action
    when 'rewrite'
      params[:content].is_a?(String) && Captain::RewriteService::ALLOWED_OPERATIONS.map(&:to_s).include?(params[:operation])
    when 'follow_up'
      valid_follow_up?(params)
    else
      %w[summarize reply_suggestion].include?(action)
    end
  end

  def self.valid_follow_up?(params)
    context = params[:follow_up_context]
    return false unless params[:message].is_a?(String) && context.is_a?(Hash)
    return false unless %w[event_name original_context last_response].all? { |key| context[key].is_a?(String) }

    history = context.fetch('conversation_history', [])
    history.is_a?(Array) && history.all? { |item| valid_history_item?(item) }
  end

  def self.valid_history_item?(item)
    item.is_a?(Hash) && HISTORY_ROLES.include?(item['role']) && item['content'].is_a?(String)
  end
end
