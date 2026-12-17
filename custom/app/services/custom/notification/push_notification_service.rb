module Custom::Notification::PushNotificationService
  WEB_PUSH_OPTIONS = {
    ttl: 1.day.to_i,
    urgency: 'high',
    ssl_timeout: 5,
    open_timeout: 5,
    read_timeout: 5
  }.freeze

  private

  def user_subscribed_to_notification?
    eligible = Custom::Notification::DeliveryAccess.allowed?(notification) &&
               notification_settings.find_by(account_id: notification.account_id)&.public_send("push_#{notification.notification_type}?")
    unless eligible
      Rails.logger.info("Push discarded user_id=#{user.id} account_id=#{notification.account_id} notification_id=#{notification.id} result=discarded")
    end

    eligible || false
  end

  def push_message
    super.merge(
      body: notification.push_message_body,
      icon: GlobalConfigService.load('PWA_ICON_URL', '/favicon-512x512.png'),
      user_id: user.id,
      account_id: notification.account_id,
      notification_id: notification.id,
      action_labels: notification.notification_action_labels
    )
  end

  def browser_push_payload(subscription)
    payload = super
    payload.merge(message: Custom::Notification::BrowserPushPayload.generate(JSON.parse(payload[:message])), **WEB_PUSH_OPTIONS)
  end

  def send_browser_push(subscription)
    return unless can_send_browser_push?(subscription)
    return Custom::Notification::PushDeliveryRecorder.record(subscription, status: 'expired') unless subscription.supported_browser_push_endpoint?

    WebPush.payload_send(**browser_push_payload(subscription))
    Rails.logger.info("Browser push accepted #{push_log_context(subscription)}")
    Custom::Notification::PushDeliveryRecorder.record(subscription, status: 'accepted')
  rescue StandardError => e
    handle_browser_push_error(e, subscription)
  end

  def handle_browser_push_error(error, subscription)
    Custom::Notification::PushDeliveryRecorder.record(
      subscription,
      status: expired_browser_push?(error) ? 'expired' : 'failed',
      error: error
    )
    context = push_log_context(subscription, error)

    case error
    when WebPush::ExpiredSubscription, WebPush::InvalidSubscription
      Rails.logger.info("WebPush subscription expired #{context}")
    when WebPush::Unauthorized
      Rails.logger.error("WebPush authentication failed #{context}")
    when WebPush::TooManyRequests
      Rails.logger.warn("WebPush rate limited #{context}")
    when Errno::ECONNRESET, Net::OpenTimeout, Net::ReadTimeout, Socket::ResolutionError
      Rails.logger.error("WebPush operation error #{context}")
    else
      Rails.logger.error("WebPush failed #{context}")
    end
  end

  def send_fcm_push(subscription)
    super
  rescue Custom::Notification::FirebaseCredentials::InvalidConfiguration => e
    # Keep the subscription and continue other devices; never log the credential or fall back to a relay.
    Rails.logger.error("FCM configuration invalid #{push_log_context(subscription, e)}")
  end

  def remove_subscription_if_error(subscription, response)
    if JSON.parse(response[:body])['results']&.first&.keys&.include?('error')
      subscription.destroy!
    else
      Rails.logger.info("FCM push accepted #{push_log_context(subscription)}")
    end
  end

  def expired_browser_push?(error)
    error.is_a?(WebPush::ExpiredSubscription) || error.is_a?(WebPush::InvalidSubscription)
  end

  def push_log_context(subscription, error = nil)
    if subscription.browser_push?
      return Custom::Notification::BrowserPushLogContext.build(user_id: user.id, subscription: subscription, error: error) +
             " account_id=#{notification.account_id} notification_id=#{notification.id}"
    end

    context = "user_id=#{user.id} subscription_id=#{subscription.id} type=#{subscription.subscription_type} result=#{error ? 'failed' : 'accepted'}"
    error ? "#{context} error_class=#{error.class.name}" : context
  end
end
