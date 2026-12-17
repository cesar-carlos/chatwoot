require 'rails_helper'

RSpec.describe Custom::Notification::PruneStaleSubscriptionsJob do
  let(:user) { create(:user) }

  def browser_subscription(created_at:, last_synced_at: nil, last_push_at: nil, last_push_status: nil, endpoint: "https://fcm.googleapis.com/fcm/send/#{SecureRandom.hex(4)}")
    create(
      :notification_subscription,
      :browser_push,
      user: user,
      identifier: endpoint,
      subscription_attributes: { endpoint: endpoint },
      created_at: created_at,
      updated_at: created_at,
      last_synced_at: last_synced_at,
      last_push_at: last_push_at,
      last_push_status: last_push_status
    )
  end

  it 'retains a recent acceptance through later failures until its 60-day window expires' do
    subscription = browser_subscription(created_at: 90.days.ago)
    recorder = Custom::Notification::PushDeliveryRecorder
    accepted_at = 59.days.ago.change(usec: 0)

    travel_to(accepted_at) { recorder.record(subscription, status: 'accepted') }
    recorder.record(subscription, status: 'failed')

    travel_to(accepted_at + 60.days) do
      described_class.perform_now
      expect(subscription.reload.last_push_status).to eq('failed')
    end

    travel_to(accepted_at + 60.days + 1.second) do
      described_class.perform_now
      expect(NotificationSubscription.exists?(subscription.id)).to be(false)
    end
  end

  it 'rechecks activity before deleting a batch and counts only the rows removed' do
    stale = browser_subscription(created_at: 90.days.ago)
    synced = browser_subscription(created_at: 90.days.ago)
    delivered = browser_subscription(created_at: 90.days.ago)

    # Interleave the writes after the SELECT returned its candidate IDs and before the DELETE.
    refresh = lambda do |event|
      next unless event.payload[:sql].match?(/SELECT .* FROM "notification_subscriptions".* ORDER BY /i)

      synced.update!(last_synced_at: Time.current)
      Custom::Notification::PushDeliveryRecorder.record(delivered, status: 'accepted')
    end
    allow(Rails.logger).to receive(:info)
    ActiveSupport::Notifications.subscribed(refresh, 'sql.active_record') { described_class.perform_now }

    expect(NotificationSubscription.exists?(stale.id)).to be(false)
    expect(NotificationSubscription.where(id: [synced.id, delivered.id]).count).to eq(2)
    expect(Rails.logger).to have_received(:info).with('Pruned stale browser push subscriptions count=1')
  end

  it 'removes stale browser subscriptions that have not received an accepted push' do
    stale = browser_subscription(created_at: 61.days.ago)
    synced = browser_subscription(created_at: 90.days.ago, last_synced_at: 1.day.ago)
    delivered = browser_subscription(
      created_at: 90.days.ago,
      last_synced_at: 90.days.ago,
      last_push_at: 1.day.ago,
      last_push_status: 'accepted'
    )
    old_delivery = browser_subscription(
      created_at: 90.days.ago,
      last_push_at: 61.days.ago,
      last_push_status: 'accepted'
    )
    failed = browser_subscription(
      created_at: 90.days.ago,
      last_synced_at: 90.days.ago,
      last_push_at: 1.day.ago,
      last_push_status: 'failed'
    )
    fcm = create(:notification_subscription, :fcm, user: user, identifier: 'phone', created_at: 90.days.ago, updated_at: 90.days.ago)

    allow(Rails.logger).to receive(:info)
    described_class.perform_now
    expect(Rails.logger).to have_received(:info).with('Pruned stale browser push subscriptions count=3')

    expect(NotificationSubscription.where(id: [stale.id, old_delivery.id, failed.id])).to be_empty
    expect(NotificationSubscription.where(id: [synced.id, delivered.id, fcm.id]).count).to eq(3)
  end
end
