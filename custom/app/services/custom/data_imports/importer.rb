module Custom::DataImports::Importer
  private

  def import_contact_item(item, contact_payload, source_id, already_handled)
    Custom::DataImports::ContactLabel.new(@data_import).with_labels do |labels|
      @import_labels = labels.map(&:title)
      Custom::DataImports::PhoneImportLock.synchronize(@account.id, normalized_phone(contact_payload)) { super }
    end
  end

  def update_existing_contact(contact, contact_payload)
    super.tap { Custom::DataImports::SilentLabels.apply(contact, @import_labels) if @import_labels.present? }
  end

  def reuse_mapped_contact(item, mapping, mapped_contact, already_handled:)
    Custom::DataImports::SilentLabels.apply(mapped_contact, @import_labels) if @import_labels.present?
    super
  end

  def find_existing_contact(contact_payload)
    candidates = Custom::DataImports::PhoneCandidates.for(normalized_phone(contact_payload))
    return super if candidates.size < 2

    contacts = @account.contacts.where(phone_number: candidates).to_a
    contacts << super
    contacts = contacts.compact.uniq(&:id)
    raise CustomExceptions::DataImport::InvalidCsvError, 'The identifiers match different contacts.' if contacts.size > 1

    contacts.first
  end
end
