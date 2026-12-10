module Custom::Notification::ResolveJobRecord
  def perform(notification)
    # New jobs carry an ID. Legacy jobs with an existing GlobalID remain compatible.
    record = notification.is_a?(Notification) ? notification : Notification.find_by(id: notification)
    return unless record

    super(record)
  end
end
