class Custom::Contacts::LabelOperationExecution
  BATCH_SIZE = 500

  def initialize(record)
    @record = record
  end

  def perform
    ids = @record.items.where(status: 'pending').order(:id).limit(BATCH_SIZE).pluck(:id)
    ids.each { |id| process_item(id) }
    @record.with_lock do
      return false unless %w[queued processing].include?(@record.status)

      Custom::Contacts::LabelOperationGuard.with_access(@record) { nil }
      return true if @record.items.exists?(status: 'pending')

      status = @record.items.exists?(status: 'failed') ? 'completed_with_errors' : 'completed'
      @record.update!(status: status, completed_at: Time.current)
      false
    end
  end

  private

  def process_item(id)
    @record.with_lock do
      return unless %w[queued processing].include?(@record.status)

      Custom::Contacts::LabelOperationGuard.with_access(@record) do
        item = @record.items.lock.find(id)
        return unless item.status == 'pending'

        # Savepoint rolls back a failed contact change without losing its failure result.
        begin
          Contact.transaction(requires_new: true) { apply(item) }
        rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed
          item.reload.update!(status: 'failed', error_code: 'contact_update_failed')
        end
        @record.update!(status: 'processing', updated_at: Time.current)
      end
    end
  end

  def apply(item)
    contact = @record.account.contacts.lock.find_by(id: item.contact_id)
    return item.update!(status: 'skipped', error_code: 'contact_deleted') unless contact

    result = Custom::Contacts::SilentLabelChange.new(contact: contact, operation: @record.operation,
                                                     source: @record.label_snapshot.dig('source', 'title'),
                                                     destination: @record.label_snapshot.dig('destination', 'title')).perform
    item.update!(status: result.to_s)
  end
end
