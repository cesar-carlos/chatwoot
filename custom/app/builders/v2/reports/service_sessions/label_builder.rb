class V2::Reports::ServiceSessions::LabelBuilder < V2::Reports::ServiceSessions::BaseBuilder
  def build
    labels = labels_for_rows
    return [] if labels.empty?

    open_counts = open_sessions_by_label
    closed_by_label = closed_sessions_by_label.index_by(&:first)

    sort_grouped_rows(
      labels.map do |label|
        closed_row = closed_by_label[label.title] || [label.title, 0, nil]
        {
          id: label.id,
          name: label.title,
          open_sessions_count: open_counts[label.title] || 0,
          closed_sessions_count: closed_row[1] || 0,
          avg_session_duration: closed_row[2]&.to_f
        }
      end
    )
  end

  private

  def labels_for_rows
    scope = account.labels
    scope = scope.where(id: label_ids) if label_ids.present?
    scope.to_a
  end

  def open_sessions_by_label
    scope = open_sessions_scope.joins(CONVERSATION_LABEL_JOIN_SQL)
    scope = filter_group_labels(scope)

    scope.group('service_session_tags.name').count
  end

  def closed_sessions_by_label
    scope = join_conversations(closed_sessions_scope).joins(CONVERSATION_LABEL_JOIN_SQL)
    scope = filter_group_labels(scope)

    scope.group('service_session_tags.name').pluck(
      'service_session_tags.name',
      Arel.sql('COUNT(DISTINCT reporting_events.id)'),
      Arel.sql("AVG(reporting_events.#{metric_column})")
    )
  end

  def filter_group_labels(scope)
    return scope if label_ids.blank?

    scope.where(service_session_tags: { name: account.labels.where(id: label_ids).select(:title) })
  end
end
