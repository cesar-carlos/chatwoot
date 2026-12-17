class Custom::DataImports::Data7::ContactWriter < DataImports::Csv::ContactWriter
  attr_reader :warnings

  def perform(fields)
    @warnings = []
    contact, outcome = super
    [contact, outcome == 'updated' && !@changed ? 'unchanged' : outcome]
  end

  private

  def persist(contact)
    @changed = contact.changed?
    return contact if contact.persisted? && !@changed

    contact.updated_at = Time.current if @changed

    super
  end

  def matched_contact
    candidates = Custom::DataImports::PhoneCandidates.for(@fields['phone_number'])
    matches = @account.contacts.lock.where(phone_number: candidates).to_a
    raise CustomExceptions::DataImport::InvalidCsvError, 'Phone variants match different contacts.' if matches.size > 1

    matches.first
  end

  def assign_fields(contact)
    contact.name = @fields['name'] if contact.name.blank?
    contact.phone_number = @fields['phone_number'] if contact.phone_number.blank?
    assign_email(contact)
    preserve_location(contact)
    contact.created_at ||= Time.current
  end

  def preserve_location(contact)
    attributes = contact.additional_attributes.to_h
    attributes['country'] = contact.country_code.presence || attributes['country'].presence || @fields['country']
    attributes['city'] = contact.location if contact.location.present?
    contact.additional_attributes = attributes
  end

  def assign_email(contact)
    return if contact.email.present? || @fields['email'].blank?

    if @account.contacts.where.not(id: contact.id).exists?(['LOWER(email) = ?', @fields['email']])
      @warnings << 'email_in_use'
    else
      contact.email = @fields['email']
    end
  end
end
