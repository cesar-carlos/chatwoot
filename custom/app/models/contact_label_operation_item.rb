class ContactLabelOperationItem < ApplicationRecord
  belongs_to :contact_label_operation
  validates :status, inclusion: { in: %w[pending changed unchanged skipped failed] }
end
