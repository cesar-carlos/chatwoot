require 'rails_helper'

RSpec.describe AsyncDispatcher do
  it 'has no asynchronous consumer for notification updates' do
    expect(described_class.new.listeners).not_to include(an_object_responding_to(:notification_updated))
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
