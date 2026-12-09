module Custom::Labelable
  def add_labels(new_labels = nil)
    return if new_labels.blank?
    return super if new_record?

    change_labels(add: Array(new_labels))
  end

  def remove_labels(labels)
    change_labels(remove: Array(labels))
  end

  def change_labels(add: [], remove: [])
    # Keep intentional non-label edits, but derive the label list from the locked row.
    pending_attributes = attributes.slice(*changed_attribute_names_to_save).except('cached_label_list')
    reload.with_lock do
      assign_attributes(pending_attributes)
      update!(label_list: (label_list.to_a - remove) | add)
    end
  end
end
