class Custom::DataImports::PhoneCandidates
  def self.for(phone)
    return [] if phone.blank?
    return [phone] unless phone.match?(/\A\+55\d{10,11}\z/)

    Whatsapp::PhoneNormalizers::BrazilPhoneNormalizer.new.contact_candidates(phone.delete_prefix('+')).map { |digits| "+#{digits}" }
  end
end
