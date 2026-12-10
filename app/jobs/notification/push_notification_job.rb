class Notification::PushNotificationJob < ApplicationJob
  queue_as :default

  def perform(notification)
    Notification::PushNotificationService.new(notification: notification).perform
  end
end

# FORK: resolve IDs at execution so deleted notifications are harmless.
Notification::PushNotificationJob.prepend_mod_with('Notification::PushNotificationJob')
