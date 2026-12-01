class V2::Reports::ServiceSessions::InboxBuilder < V2::Reports::ServiceSessions::BaseBuilder
  def build
    open_counts = open_sessions_scope.group(:inbox_id).count
    closed_by_inbox = closed_sessions_by_inbox
    inbox_ids = inbox_ids_for_rows(open_counts, closed_by_inbox)
    inboxes_by_id = Inbox.where(id: inbox_ids.compact).index_by(&:id)

    sort_grouped_rows(
      inbox_ids.map do |id|
        build_inbox_row(id, inboxes_by_id[id], open_counts[id], closed_by_inbox[id])
      end
    )
  end

  private

  def closed_sessions_by_inbox
    closed_sessions_scope.group(:inbox_id).pluck(
      :inbox_id,
      Arel.sql('COUNT(*)'),
      Arel.sql("AVG(reporting_events.#{metric_column})")
    ).index_by(&:first)
  end

  def inbox_ids_for_rows(open_counts, closed_by_inbox)
    activity_ids = (open_counts.keys + closed_by_inbox.keys).uniq
    return ([inbox_id.to_i] + activity_ids).uniq if inbox_id.present?

    (account.inboxes.pluck(:id) + activity_ids).uniq
  end

  def build_inbox_row(id, inbox, open_count, closed_row)
    closed_row ||= [id, 0, nil]
    {
      id: id,
      name: inbox&.name,
      open_sessions_count: open_count || 0,
      closed_sessions_count: closed_row[1] || 0,
      avg_session_duration: closed_row[2]&.to_f
    }
  end
end
