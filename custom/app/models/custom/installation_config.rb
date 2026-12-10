module Custom::InstallationConfig
  def self.prepended(base)
    base.validate :validate_firebase_credentials
  end

  private

  def validate_firebase_credentials
    return unless name == 'FIREBASE_CREDENTIALS' && serialized_value_changed? && value.present?

    Custom::Notification::FirebaseCredentials.validate!(value)
  rescue Custom::Notification::FirebaseCredentials::InvalidConfiguration
    errors.add(:value, I18n.t('firebase_credentials.invalid'))
  end
end
