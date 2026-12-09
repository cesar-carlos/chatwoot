class ContactLabelOperationPolicy < ApplicationPolicy
  def create?
    return false unless account_user

    account_user.permissions.intersect?(%w[administrator agent contact_manage])
  end

  def index?
    create?
  end

  def show?
    create? && record.account_id == account.id && (record.user_id == user.id || account_user.administrator?)
  end

  def confirm?
    create? && record.account_id == account.id && record.user_id == user.id
  end

  alias resume? confirm?
end
