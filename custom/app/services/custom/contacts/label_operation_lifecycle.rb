class Custom::Contacts::LabelOperationLifecycle
  CONFIRMED_STATUSES = %w[queued processing completed completed_with_errors].freeze

  def initialize(record)
    @record = record
  end

  def confirm!
    @record.with_lock do
      return if CONFIRMED_STATUSES.include?(@record.status)
      raise ArgumentError, 'This operation is not ready for confirmation.' unless @record.status == 'ready'
      return @record.update!(status: 'expired') if @record.expires_at <= Time.current

      Custom::Contacts::LabelOperationGuard.with_access(@record) { @record.update!(status: 'queued') }
      Custom::Contacts::ExecuteLabelOperationJob.perform_later(@record.id)
    end
  rescue Custom::Contacts::LabelOperationGuard::Halt => e
    @record.with_lock { @record.update!(status: 'failed', error_code: e.message, completed_at: Time.current) }
  end

  def resume!
    @record.with_lock do
      raise ArgumentError, 'This operation cannot be resumed yet.' unless @record.stalled?

      @record.update!(updated_at: Time.current)
      job = @record.status == 'preparing' ? Custom::Contacts::PrepareLabelOperationJob : Custom::Contacts::ExecuteLabelOperationJob
      job.perform_later(@record.id)
    end
  end
end
