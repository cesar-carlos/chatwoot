class Custom::DataImports::SilentLabels
  def self.apply(contact, titles)
    return if titles.empty?

    contact.reload.with_lock do
      tags = ActsAsTaggableOn::Tag.find_or_create_all_with_like_by_name(titles)
      tags.each { |tag| contact.taggings.find_or_create_by!(tag: tag, context: 'labels') }
    end
  end
end
