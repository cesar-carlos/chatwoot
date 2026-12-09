class Custom::Contacts::ExecuteLabelOperationJob < ApplicationJob
  queue_as :low

  def perform(id)
    record = ContactLabelOperation.find_by(id: id)
    return unless record

    more = Custom::Contacts::LabelOperationExecution.new(record).perform
    self.class.perform_later(record.id) if more
  rescue Custom::Contacts::LabelOperationGuard::Halt => e
    record.with_lock do
      record.update!(status: 'failed', error_code: e.message, completed_at: Time.current) if %w[queued processing].include?(record.status)
    end
  rescue ArgumentError
    record.with_lock do
      record.update!(status: 'failed', error_code: 'invalid_selection', completed_at: Time.current) if %w[queued processing].include?(record.status)
    end
  end
end
