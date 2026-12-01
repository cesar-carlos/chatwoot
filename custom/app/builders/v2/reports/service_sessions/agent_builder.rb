class V2::Reports::ServiceSessions::AgentBuilder < V2::Reports::ServiceSessions::BaseBuilder
  def build
    open_counts = open_sessions_scope.group(:assignee_id).count
    closed_by_user = closed_sessions_by_agent
    agent_ids = agent_ids_for_rows(open_counts, closed_by_user)
    users_by_id = User.where(id: agent_ids.compact).index_by(&:id)

    sort_grouped_rows(
      agent_ids.map do |agent_id|
        build_agent_row(agent_id, users_by_id[agent_id], open_counts[agent_id], closed_by_user[agent_id])
      end
    )
  end

  private

  def closed_sessions_by_agent
    closed_sessions_scope.group(:user_id).pluck(
      :user_id,
      Arel.sql('COUNT(*)'),
      Arel.sql("AVG(reporting_events.#{metric_column})")
    ).index_by(&:first)
  end

  def agent_ids_for_rows(open_counts, closed_by_user)
    activity_ids = (open_counts.keys + closed_by_user.keys).uniq
    return (user_ids + activity_ids).uniq if user_ids.present?

    (account.account_users.pluck(:user_id) + activity_ids).uniq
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
