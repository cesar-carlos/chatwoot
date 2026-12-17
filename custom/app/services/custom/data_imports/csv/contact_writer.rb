module Custom::DataImports::Csv::ContactWriter
  def initialize(account, data_import: nil)
    @data_import = data_import
    super(account)
  end

  def perform(fields)
    Custom::DataImports::ContactLabel.new(@data_import).with_labels do |labels|
      @import_labels = labels.map(&:title)
      Custom::DataImports::PhoneImportLock.synchronize(@account.id, normalize_fields(fields)['phone_number']) { super }
    end
  end

  private

  def apply_labels(contact, labels)
    Custom::DataImports::SilentLabels.apply(contact, (labels + (@import_labels || [])).uniq)
  end

  def matched_contact
    contacts = %w[identifier email phone_number].flat_map do |field|
      next [] if @fields[field].blank?

      values = field == 'phone_number' ? Custom::DataImports::PhoneCandidates.for(@fields[field]) : @fields[field]
      @account.contacts.lock.where(field => values).to_a
    end.uniq(&:id)
    raise CustomExceptions::DataImport::InvalidCsvError, 'The identifiers match different contacts.' if contacts.size > 1

    contacts.first
  end

  def assign_fields(contact)
    # Keep the address already used by the contact's channels when only its spelling differs.
    if contact.persisted? && Custom::DataImports::PhoneCandidates.for(@fields['phone_number']).include?(contact.phone_number)
      @fields['phone_number'] = contact.phone_number
    end
    super
  end
end
