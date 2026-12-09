module Custom::LabelPolicy
  def create?
    super || delegated_label_management?
  end

  def update?
    super || delegated_label_management?
  end

  def show?
    super || delegated_label_management?
  end

  def destroy?
    super || delegated_label_management?
  end

  private

  def delegated_label_management?
    account_user&.permissions&.include?('label_manage') || false
  end
end
