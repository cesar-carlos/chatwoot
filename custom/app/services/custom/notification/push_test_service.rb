module Custom::Notification::PushTestService
  private

  def test_browser_push(subscription)
    return result(subscription, 'browser_push', :skipped, 'VAPID keys not configured') unless VapidService.public_key
    return result(subscription, 'browser_push', :skipped, 'Unsupported push service endpoint') unless subscription.supported_browser_push_endpoint?

    test_tag = "push-test-#{SecureRandom.uuid}"
    WebPush.payload_send(**browser_push_payload(subscription, test_tag))
    Rails.logger.info("Browser push test accepted #{Custom::Notification::BrowserPushLogContext.build(user_id: user.id, subscription: subscription)}")
    Custom::Notification::PushDeliveryRecorder.record(subscription, status: 'accepted')
    result(subscription, 'browser_push', :success, 'Accepted by push service; device display is not confirmed').merge(test_tag: test_tag)
  rescue StandardError => e
    Rails.logger.warn(
      "Browser push test failed #{Custom::Notification::BrowserPushLogContext.build(user_id: user.id, subscription: subscription, error: e)}"
    )
    expired = e.is_a?(WebPush::ExpiredSubscription) || e.is_a?(WebPush::InvalidSubscription)
    Custom::Notification::PushDeliveryRecorder.record(subscription, status: expired ? 'expired' : 'failed', error: e)
    result(subscription, 'browser_push', :failure, 'Push service did not accept the test notification')
  end

  def browser_push_payload(subscription, test_tag)
    payload = super(subscription)
    message = JSON.parse(payload[:message]).merge(
      'tag' => test_tag,
      'body' => resolved_body,
      'icon' => GlobalConfigService.load('PWA_ICON_URL', '/favicon-512x512.png')
    )

    payload.merge(
      message: Custom::Notification::BrowserPushPayload.generate(message),
      **Custom::Notification::PushNotificationService::WEB_PUSH_OPTIONS
    )
  end
end
