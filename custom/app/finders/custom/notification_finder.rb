module Custom::NotificationFinder
  private

  def accessible_conversations
    return super if account_user&.custom_role_id.blank?

    Custom::Notification::AccessibleScope.new(current_user, current_account).conversations
  end

  def find_all_notifications
    @notifications = Custom::Notification::AccessibleScope.for(user: current_user, account: current_account)
  end
end
