class ContactLabelOperation < ApplicationRecord
  STATUSES = %w[preparing ready queued processing completed completed_with_errors failed expired].freeze
  ACTIVE_STATUSES = %w[preparing queued processing].freeze
  REVIEW_LIFETIME = 30.minutes
  STALLED_AFTER = 5.minutes

  attr_readonly :account_id, :user_id, :operation, :selection, :label_snapshot

  belongs_to :account
  belongs_to :user, optional: true
  has_many :items, class_name: 'ContactLabelOperationItem', dependent: :delete_all
  validates :operation, inclusion: { in: Custom::Contacts::SilentLabelChange::OPERATIONS }
  validates :status, inclusion: { in: STATUSES }

  def stalled?
    ACTIVE_STATUSES.include?(status) && updated_at < STALLED_AFTER.ago
  end
end
