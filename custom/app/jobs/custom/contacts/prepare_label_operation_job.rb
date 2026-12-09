class Custom::Contacts::PrepareLabelOperationJob < ApplicationJob
  queue_as :low

  def perform(id)
    record = ContactLabelOperation.find_by(id: id)
    return unless record

    Custom::Contacts::LabelOperationPreparation.new(record).perform
  rescue Custom::Contacts::LabelOperationGuard::Halt => e
    record.with_lock do
      record.update!(status: 'failed', error_code: e.message, completed_at: Time.current) if %w[preparing].include?(record.status)
    end
  rescue ArgumentError
    record.with_lock do
      record.update!(status: 'failed', error_code: 'invalid_selection', completed_at: Time.current) if %w[preparing].include?(record.status)
    end
  end
end
