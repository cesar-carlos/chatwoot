class Custom::Contacts::LabelOperationPreparation
  def initialize(record)
    @record = record
  end

  def perform
    @record.with_lock do
      return unless @record.status == 'preparing'

      Custom::Contacts::LabelOperationGuard.with_access(@record) do
        snapshot_contacts
        @record.update!(status: 'ready', expected_changes: expected_changes,
                        expires_at: ContactLabelOperation::REVIEW_LIFETIME.from_now)
      end
    end
  end

  private

  def snapshot_contacts
    selection = Custom::Contacts::LabelSelection.new(account: @record.account, user: @record.user, options: @record.selection)
    # One INSERT SELECT freezes the set; no pagination drift while contacts change.
    contacts = selection.validate!.contacts
    contacts = contacts.tagged_with(@record.label_snapshot.dig('source', 'title')) if %w[remove replace].include?(@record.operation)
    ids = contacts.reorder(nil).reselect('contacts.id').distinct.to_sql
    ContactLabelOperationItem.connection.execute(<<~SQL.squish)
      INSERT INTO contact_label_operation_items (contact_label_operation_id, contact_id, status)
      SELECT #{@record.id.to_i}, selected.id, 'pending' FROM (#{ids}) selected
      ON CONFLICT (contact_label_operation_id, contact_id) DO NOTHING
    SQL
  end

  def expected_changes
    candidates = @record.account.contacts.where(id: @record.items.select(:contact_id))
    source = @record.label_snapshot.dig('source', 'title')
    destination = @record.label_snapshot.dig('destination', 'title')
    candidates = candidates.tagged_with(source) if source
    candidates = candidates.where.not(id: @record.account.contacts.tagged_with(destination).reselect('contacts.id')) if @record.operation == 'add'
    candidates.distinct.count(:id)
  end
end
