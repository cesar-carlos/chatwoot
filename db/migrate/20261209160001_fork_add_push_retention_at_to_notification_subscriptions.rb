# FORK: retain browser subscriptions across transient delivery failures
class ForkAddPushRetentionAtToNotificationSubscriptions < ActiveRecord::Migration[7.2]
  def up
    add_column :notification_subscriptions, :push_retention_at, :datetime

    # Older workers kept only the latest attempt. A failure may have overwritten a success.
    execute <<~SQL.squish
      UPDATE notification_subscriptions
      SET push_retention_at = last_push_at
      WHERE subscription_type = 1 AND last_push_status IN ('accepted', 'failed')
        AND last_push_at IS NOT NULL
    SQL
  end

  def down
    remove_column :notification_subscriptions, :push_retention_at
  end
end
