module Enterprise::Api::V1::NotificationSubscriptionsController
  def create
    return render_could_not_create_error(I18n.t('errors.notification_subscription.voip_attributes_required')) if voip_attributes_missing?

    super
  end

  # Logout can supply either token; both subscriptions belong to the same device.
  def destroy
    # FORK: match only native tokens and keep each device identifier paired with its type.
    subscriptions = current_user.notification_subscriptions.where(subscription_type: %i[fcm apns_voip])
    subscription = subscriptions.find_by("subscription_attributes->>'push_token' = ?", params[:push_token])
    return head :ok unless subscription

    targets = subscriptions.where(id: subscription.id)
    targets = targets.or(paired_subscription(subscriptions, subscription)) if subscription.identifier.present?
    targets.delete_all
    head :ok
  end

  private

  # FORK: only strip the voip: prefix from a VoIP identifier.
  def paired_subscription(subscriptions, subscription)
    return subscriptions.apns_voip.where(identifier: "voip:#{subscription.identifier}") if subscription.fcm?

    subscriptions.fcm.where(identifier: subscription.identifier.delete_prefix('voip:'))
  end

  def voip_attributes_missing?
    return false unless notification_subscription_params[:subscription_type] == 'apns_voip'

    attributes = notification_subscription_params[:subscription_attributes] || {}
    [attributes[:device_id], attributes[:push_token]].any? { |value| !value.is_a?(String) || value.blank? }
  end
end
