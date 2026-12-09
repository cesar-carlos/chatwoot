class Custom::Contacts::SilentLabels
  def self.change(contact, add: [], remove: [])
    contact.reload.with_lock do
      contact.taggings.joins(:tag).where(context: 'labels', tags: { name: remove }).each(&:destroy!) if remove.any?
      tags = ActsAsTaggableOn::Tag.find_or_create_all_with_like_by_name(add)
      tags.each { |tag| contact.taggings.find_or_create_by!(tag: tag, context: 'labels') }
    end
  end
end
