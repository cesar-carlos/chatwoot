class Custom::DataImports::SilentLabels
  def self.apply(contact, titles)
    return if titles.empty?

    Custom::Contacts::SilentLabels.change(contact, add: titles)
  end
end
