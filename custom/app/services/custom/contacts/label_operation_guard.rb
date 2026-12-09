class Custom::Contacts::LabelOperationGuard
  class Halt < StandardError; end

  def self.with_access(record)
    authorize!(record)
    validate_labels!(record)
    yield
  end

  def self.authorize!(record)
    membership = record.account.account_users.lock('FOR SHARE').find_by(user_id: record.user_id)
    membership.custom_role&.lock!('FOR SHARE') if membership.respond_to?(:custom_role)
    context = { account: record.account, user: record.user, account_user: membership }
    raise Halt, 'access_revoked' unless ContactLabelOperationPolicy.new(context, record).create?
  end

  def self.validate_labels!(record)
    record.label_snapshot.values.sort_by { |label| label.fetch('id') }.each do |snapshot|
      label = record.account.labels.lock('FOR SHARE').find_by(id: snapshot.fetch('id'))
      raise Halt, 'label_changed' unless label && label.title == snapshot.fetch('title')
    end
  end

  private_class_method :authorize!, :validate_labels!
end
