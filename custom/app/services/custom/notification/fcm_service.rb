module Custom::Notification::FcmService
  def fcm_client
    # Validate before token caching: malformed configuration is not a transient Google failure.
    Custom::Notification::FirebaseCredentials.validate!(@credentials)
    super
  end
end
