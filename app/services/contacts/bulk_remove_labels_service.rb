class Contacts::BulkRemoveLabelsService
  def initialize(account:, contact_ids:, labels:)
    @account = account
    @contact_ids = Array(contact_ids)
    @labels = Array(labels).compact_blank
  end

  def perform
    return { success: true, updated_contact_ids: [] } if @contact_ids.blank? || @labels.blank?

    contacts = @account.contacts.where(id: @contact_ids)

    contacts.find_each do |contact|
      # FORK: preserve concurrent label edits.
      contact.remove_labels(@labels)
    end

    { success: true, updated_contact_ids: contacts.pluck(:id) }
  end
end
