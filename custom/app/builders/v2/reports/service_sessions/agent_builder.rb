class V2::Reports::ServiceSessions::AgentBuilder < V2::Reports::ServiceSessions::BaseBuilder
  def build
    open_counts = open_sessions_scope.group(:assignee_id).count
    closed_by_user = closed_sessions_by_agent
    user_ids = (account.account_users.pluck(:user_id) + open_counts.keys + closed_by_user.keys).uniq
    users_by_id = User.where(id: user_ids.compact).index_by(&:id)

    user_ids.map do |user_id|
      build_agent_row(user_id, users_by_id[user_id], open_counts[user_id], closed_by_user[user_id])
    end
  end

  private

  def closed_sessions_by_agent
    closed_sessions_scope.group(:user_id).pluck(
      :user_id,
      Arel.sql('COUNT(*)'),
      Arel.sql("AVG(reporting_events.#{metric_column})")
    ).index_by(&:first)
  end

  def build_agent_row(user_id, user, open_count, closed_row)
    closed_row ||= [user_id, 0, nil]
    {
      id: user_id || 0,
      name: user&.name,
      open_sessions_count: open_count || 0,
      closed_sessions_count: closed_row[1] || 0,
      avg_session_duration: closed_row[2]&.to_f
    }
  end
end
