# frozen_string_literal: true

class Custom::Notification::PushDeliveryRecorder
  STATUSES = %w[accepted failed expired].freeze
  ERROR_LIMIT = 255
  REGISTRATION_FIELDS = %i[user_id identifier subscription_attributes last_synced_at].freeze

  def self.record(subscription, status:, error: nil)
    return unless STATUSES.include?(status)
    return unless subscription&.persisted?

    # Compare the registration used for the request under lock, after the provider has replied.
    NotificationSubscription.transaction do
      current = NotificationSubscription.browser_push.lock.find_by(id: subscription.id)
      next unless current && current.slice(*REGISTRATION_FIELDS) == subscription.slice(*REGISTRATION_FIELDS)

      write_result(current, status, error)
      current.destroy! if status == 'expired'
    end
  end

  def self.write_result(subscription, status, error)
    now = Time.current
    attributes = { last_push_at: now, last_push_status: status, last_push_error: error_summary(error) }
    attributes[:push_retention_at] = now if status == 'accepted'

    subscription.update_columns(attributes) # rubocop:disable Rails/SkipsModelValidations -- delivery metadata must not touch updated_at
  end

  private_class_method :write_result

  def self.error_summary(error)
    summary = Custom::Notification::BrowserPushLogContext.error_summary(error)
    summary&.truncate(ERROR_LIMIT, omission: '')
  end
end
