module Custom::Conversation
  extend ActiveSupport::Concern

  prepended do
    has_many_attached :evolution_go_interactive_media
    # FK has no ON DELETE CASCADE — must delete executions before the conversation.
    has_many :conversation_workflow_rule_executions, dependent: :delete_all
    before_save :capture_team_notification_transition
    before_create :apply_current_opened_by
  end

  def public_additional_attributes
    additional_attributes.except(Custom::Notification::TeamAssignmentTransition::ATTRIBUTE_KEY)
  end

  private

  def capture_team_notification_transition
    Custom::Notification::TeamAssignmentTransition.capture(self)
  end

  def apply_current_opened_by
    attrs = (additional_attributes || {}).stringify_keys
    return if attrs[Custom::Conversations::OpenedByStamper::ATTRIBUTE_KEY].present?

    value = Custom::Conversations::OpenedByStamper.normalize(Current.conversation_opened_by)
    return if value.blank?

    self.additional_attributes = attrs.merge(Custom::Conversations::OpenedByStamper::ATTRIBUTE_KEY => value)
  end

  # FORK: WhatsApp Evolution group chats stay unassigned (no inbox round-robin).
  def should_run_auto_assignment?
    return false if whatsapp_group_conversation?

    super
  end

  def whatsapp_group_conversation?
    contact_inbox&.source_id.to_s.end_with?('@g.us')
  end

  def execute_after_update_commit_callbacks
    super
    reset_first_reply_timestamp_on_single_history_reopen
    clear_unassigned_too_long_executions_on_assignee_change
  end

  def single_history_reopen_enabled?
    inbox.lock_to_single_conversation?
  end

  def reset_first_reply_timestamp_on_single_history_reopen
    return unless saved_change_to_status?
    return unless status_previously_was == 'resolved'
    return unless open? || pending?
    return unless single_history_reopen_enabled?

    # rubocop:disable Rails/SkipsModelValidations
    update_column(:first_reply_created_at, nil)
    # rubocop:enable Rails/SkipsModelValidations
  end

  def clear_unassigned_too_long_executions_on_assignee_change
    return unless saved_change_to_assignee_id?

    ConversationWorkflowRuleExecution.clear_unassigned_too_long_for!(conversation: self)
  end
end
