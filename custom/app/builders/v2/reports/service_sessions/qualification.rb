module V2::Reports::ServiceSessions::Qualification
  MINIMUM_SUPPORT_INTERACTIONS = 3

  # The preceding resolution is a hard boundary, including when the inbox uses
  # legacy lifetime durations. A message must never qualify two closed cycles.
  PREVIOUS_RESOLUTION_SQL = <<~SQL.squish.freeze
    SELECT previous.event_end_time
    FROM reporting_events previous
    WHERE previous.account_id = reporting_events.account_id
      AND previous.conversation_id = reporting_events.conversation_id
      AND previous.name = 'conversation_resolved'
      AND (previous.event_end_time, previous.id) < (reporting_events.event_end_time, reporting_events.id)
    ORDER BY previous.event_end_time DESC, previous.id DESC
    LIMIT 1
  SQL

  private

  # Agent voice notes are ordinary outgoing rows, often with blank content.
  # Phone/WhatsApp echoes have no User sender and still count as agent work.
  def qualified_sessions(scope)
    scope.where(<<~SQL.squish)
      EXISTS (
        SELECT 1 FROM messages
        WHERE #{qualifying_message_sql}
        LIMIT 1 OFFSET #{MINIMUM_SUPPORT_INTERACTIONS - 1}
      )
    SQL
  end

  def qualifying_message_sql
    <<~SQL.squish
      messages.account_id = reporting_events.account_id
        AND messages.conversation_id = reporting_events.conversation_id
        AND messages.message_type = #{Message.message_types.fetch('outgoing')}
        AND messages.private = FALSE
        AND #{human_agent_author_sql}
        AND messages.status IN (#{Message.statuses.values_at('sent', 'delivered', 'read').join(',')})
        AND #{unaffected_by_automation_sql}
        AND #{within_closed_cycle_sql('messages.created_at')}
    SQL
  end

  def human_agent_author_sql
    <<~SQL.squish
      (
        (messages.sender_type = 'User' AND messages.sender_id IS NOT NULL)
        OR #{content_attr_sql('external_echo')} = 'true'
        OR #{content_attr_sql('phone_sent')} = 'true'
      )
    SQL
  end

  def unaffected_by_automation_sql
    <<~SQL.squish
      NULLIF(#{content_attr_sql('automation_rule_id')}, '') IS NULL
        AND NULLIF(#{content_attr_sql('conversation_workflow_rule_id')}, '') IS NULL
        AND NULLIF(#{content_attr_sql('forwarded_message_id')}, '') IS NULL
        AND NULLIF(messages.additional_attributes->>'campaign_id', '') IS NULL
        AND COALESCE(#{content_attr_sql('deleted')}, 'false') <> 'true'
    SQL
  end

  def content_attr_sql(key)
    "(messages.content_attributes #>> '{}')::jsonb->>'#{key}'"
  end

  def within_closed_cycle_sql(timestamp)
    <<~SQL.squish
      #{timestamp} >= reporting_events.event_start_time
      AND #{timestamp} <= reporting_events.event_end_time
      AND #{timestamp} > COALESCE((#{PREVIOUS_RESOLUTION_SQL}), '-infinity'::timestamp)
    SQL
  end

  def qualified_first_response_scope
    # Select at most one response per qualified closed cycle, using the same
    # closing-period and entity filters as the resolution metrics.
    response_ids = closed_sessions_scope.select(Arel.sql(<<~SQL.squish))
      (SELECT response.id FROM reporting_events response
       WHERE response.account_id = reporting_events.account_id
         AND response.conversation_id = reporting_events.conversation_id
         AND response.name = 'first_response'
         AND #{within_closed_cycle_sql('response.event_end_time')}
       ORDER BY response.event_end_time, response.id LIMIT 1)
    SQL
    account.reporting_events.where(id: response_ids)
  end

  def qualified_reopened_count
    closed_sessions_scope.where("(#{PREVIOUS_RESOLUTION_SQL}) IS NOT NULL").count
  end
end
