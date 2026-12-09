class Labels::UpdateService
  pattr_initialize [:new_label_title!, :old_label_title!, :account_id!]

  def perform
    tagged_conversations.find_in_batches do |conversation_batch|
      conversation_batch.each do |conversation|
        # FORK: rename under the same lock used by interactive edits.
        conversation.with_lock do
          next unless conversation.label_list.include?(old_label_title)

          conversation.change_labels(add: [new_label_title], remove: [old_label_title])
        end
      end
    end

    tagged_contacts.find_in_batches do |contact_batch|
      contact_batch.each do |contact|
        # FORK: rename under the same lock used by interactive edits.
        contact.with_lock do
          next unless contact.label_list.include?(old_label_title)

          contact.change_labels(add: [new_label_title], remove: [old_label_title])
        end
      end
    end
  end

  private

  def tagged_conversations
    account.conversations.tagged_with(old_label_title)
  end

  def tagged_contacts
    account.contacts.tagged_with(old_label_title)
  end

  def account
    @account ||= Account.find(account_id)
  end
end
