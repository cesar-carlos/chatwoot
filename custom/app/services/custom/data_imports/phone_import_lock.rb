require 'digest'

class Custom::DataImports::PhoneImportLock
  def self.synchronize(account_id, phone)
    candidates = Custom::DataImports::PhoneCandidates.for(phone)
    return yield if candidates.size < 2

    # The transaction lock survives nested transactions until the contact is committed.
    key = Digest::SHA256.hexdigest("data-import-phone:#{account_id}:#{candidates.min}")[0, 15].to_i(16)
    Contact.transaction do
      Contact.connection.execute("SELECT pg_advisory_xact_lock(#{key})")
      yield
    end
  end
end
