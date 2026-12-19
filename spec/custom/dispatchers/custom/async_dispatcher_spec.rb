require 'rails_helper'

RSpec.describe AsyncDispatcher do
  it 'has no asynchronous consumers for notification creation or updates' do
    listeners = described_class.new.listeners
    expect(listeners).not_to include(an_object_responding_to(:notification_created))
    expect(listeners).not_to include(an_object_responding_to(:notification_updated))
  end

  it 'broadcasts creation without reloading a notification removed by deduplication' do
    account = create(:account)
    user = create(:user, account: account, role: :administrator)
    conversation = create(:conversation, account: account)
    older = build(:notification, account: account, user: user, primary_actor: conversation, created_at: 1.minute.ago)
    clear_enqueued_jobs

    expect { older.save! }
      .to have_enqueued_job(ActionCableBroadcastJob).with([user.pubsub_token], 'notification.created', anything)
    latest = create(:notification, account: account, user: user, primary_actor: conversation)

    expect(EventDispatcherJob).not_to have_been_enqueued.with('notification.created', anything, anything)
    perform_enqueued_jobs(only: Notification::RemoveDuplicateNotificationJob)
    expect(Notification.exists?(older.id)).to be(false)
    expect(Notification.exists?(latest.id)).to be(true)

    allow(Rails.logger).to receive(:error)
    perform_enqueued_jobs(only: EventDispatcherJob)
    expect(Rails.logger).not_to have_received(:error)
  end

  it 'broadcasts updates and processes deletion without reloading a deleted notification' do
    account = create(:account)
    user = create(:user, account: account, role: :administrator)
    notification = create(:notification, account: account, user: user)
    clear_enqueued_jobs

    expect { notification.update!(read_at: Time.current) }
      .to have_enqueued_job(ActionCableBroadcastJob).with([user.pubsub_token], 'notification.updated', anything)

    expect { notification.destroy! }
      .to have_enqueued_job(EventDispatcherJob).with('notification.deleted', anything, anything)

    allow(Rails.logger).to receive(:error)
    perform_enqueued_jobs(only: EventDispatcherJob)
    expect(Rails.logger).not_to have_received(:error)
  end
end
