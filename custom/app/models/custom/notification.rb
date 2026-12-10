# frozen_string_literal: true

module Custom::Notification
  def self.prepended(base)
    base.before_validation :capture_assignment_team, on: :create
  end

  def notification_action_labels
    I18n.with_locale(recipient_locale) { { open: I18n.t('notification_actions.open'), read: I18n.t('notification_actions.read') } }
  end

  def push_event_data
    payload = super.merge(user_id: user_id, action_labels: notification_action_labels)
    payload[:notification_title] = push_message_title if team_conversation_assignment?
    payload
  end

  def push_message_title
    if team_conversation_assignment?
      return I18n.t('notifications.notification_title.team_conversation_assignment',
                    display_id: conversation.display_id, team_name: assignment_team_name, locale: recipient_locale)
    end
    return voice_call_incoming_title if voice_call_incoming?

    super
  end

  def push_message_body
    return message_body(conversation.messages.incoming.last || conversation.messages.outgoing.last) if team_conversation_assignment?
    return voice_call_incoming_body if voice_call_incoming?

    super
  end

  def assignment_team_name
    (meta || {}).fetch('assignment_team_name') { conversation.team&.name }
  end

  private

  def process_notification_delivery
    Notification::PushNotificationJob.perform_later(id) if user_subscribed_to_notification?('push')
    Notification::EmailNotificationJob.perform_later(self) if user_subscribed_to_notification?('email')
    Notification::RemoveDuplicateNotificationJob.perform_later(id)
  end

  def recipient_locale
    locale = user.ui_settings['locale'].presence || account.locale
    I18n.available_locales.map(&:to_s).include?(locale.to_s) ? locale : account.locale
  end

  def capture_assignment_team
    return unless team_conversation_assignment?

    state = Custom::Notification::TeamAssignmentTransition.state(conversation)
    self.meta = (meta || {}).merge('assignment_team_id' => conversation.team_id,
                                   'assignment_team_name' => state.fetch('team_name') { conversation.team&.name },
                                   'assignment_revision' => state['revision'])
  end

  def voice_call_incoming?
    notification_type == 'voice_call_incoming'
  end

  def voice_call_incoming_title
    I18n.t(
      'notifications.notification_title.voice_call_incoming',
      display_id: conversation.display_id,
      inbox_name: primary_actor.inbox.name
    )
  end

  def voice_call_incoming_body
    contact = secondary_actor
    contact_name = contact&.name.presence || contact&.phone_number
    return I18n.t('notifications.voice_call_incoming_body', contact_name: contact_name) if contact_name.present?

    I18n.t('notifications.voice_call_incoming_body_unknown')
  end
end
