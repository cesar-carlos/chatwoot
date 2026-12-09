# frozen_string_literal: true

module Custom::NotificationSubscriptionBuilder
  def perform
    return super unless params[:subscription_type] == 'browser_push'

    NotificationSubscription.transaction { super }
  end

  def build_identifier_subscription
    super
    stamp_last_synced_at
  end

  def update_identifier_subscription
    super
    stamp_last_synced_at
  end

  private

  def identifier_subscription
    return super unless params[:subscription_type] == 'browser_push'

    @identifier_subscription ||= NotificationSubscription.lock.find_by(identifier: identifier)
  end

  def stamp_last_synced_at
    record = identifier_subscription
    return unless record&.persisted?

    synced_at = Time.current
    if record.browser_push? && record.last_synced_at
      # The timestamp also distinguishes renewals at the database's microsecond precision.
      synced_at = [synced_at, record.last_synced_at + Rational(1, 1_000_000)].max
    end
    record.update_columns(last_synced_at: synced_at) # rubocop:disable Rails/SkipsModelValidations -- sync time must not touch updated_at
  end
end
