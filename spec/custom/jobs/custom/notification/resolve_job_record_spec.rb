require 'rails_helper'

RSpec.describe Custom::Notification::ResolveJobRecord do
  [Notification::PushNotificationJob, Notification::RemoveDuplicateNotificationJob].each do |job_class|
    it "ignores deleted records when #{job_class} executes a serialized ID job" do
      notification = create(:notification)
      payload = job_class.new(notification.id).serialize
      notification.destroy!
      allow(Rails.logger).to receive(:error)
      expect { ActiveJob::Base.execute(payload) }.not_to raise_error
      expect(Rails.logger).not_to have_received(:error)
    end
  end

  it 'delivers an existing ID and preserves legacy object arguments' do
    notification = create(:notification)
    service = instance_double(Notification::PushNotificationService, perform: true)
    allow(Notification::PushNotificationService).to receive(:new).with(notification: notification).and_return(service)
    Notification::PushNotificationJob.perform_now(notification.id)
    ActiveJob::Base.execute(Notification::PushNotificationJob.new(notification).serialize)
    expect(service).to have_received(:perform).twice
  end

  it 'enqueues IDs for push and duplicate cleanup' do
    notification = build(:notification, account: create(:account))
    allow(notification).to receive(:user_subscribed_to_notification?).with('push').and_return(true)
    allow(notification).to receive(:user_subscribed_to_notification?).with('email').and_return(false)
    allow(Notification::PushNotificationJob).to receive(:perform_later)
    allow(Notification::RemoveDuplicateNotificationJob).to receive(:perform_later)
    notification.save!
    expect(Notification::PushNotificationJob).to have_received(:perform_later).with(notification.id)
    expect(Notification::RemoveDuplicateNotificationJob).to have_received(:perform_later).with(notification.id)
  end
end
