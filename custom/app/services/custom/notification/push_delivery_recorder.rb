# frozen_string_literal: true

class Custom::Notification::PushDeliveryRecorder
  STATUSES = %w[accepted failed expired].freeze
  ERROR_LIMIT = 255

  def self.record(subscription, status:, error: nil)
    return unless STATUSES.include?(status)
    return unless subscription&.persisted?

    now = Time.current
    attributes = { last_push_at: now, last_push_status: status, last_push_error: error_summary(error) }
    attributes[:push_retention_at] = now if status == 'accepted'

    subscription.update_columns(attributes) # rubocop:disable Rails/SkipsModelValidations -- delivery metadata must not touch updated_at
  end

  def self.error_summary(error)
    summary = Custom::Notification::BrowserPushLogContext.error_summary(error)
    summary&.truncate(ERROR_LIMIT, omission: '')
  end
end
