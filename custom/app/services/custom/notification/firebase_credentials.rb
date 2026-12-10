class Custom::Notification::FirebaseCredentials
  class InvalidConfiguration < StandardError; end

  REQUIRED_FIELDS = %w[project_id private_key client_email token_uri].freeze

  def self.validate!(value)
    parsed = JSON.parse(value.to_s)
    valid = parsed.is_a?(Hash) && parsed['type'] == 'service_account' &&
            REQUIRED_FIELDS.all? { |key| parsed[key].is_a?(String) && parsed[key].present? }
    raise InvalidConfiguration, 'Firebase credentials must contain a complete service account JSON.' unless valid

    parsed
  rescue JSON::ParserError
    raise InvalidConfiguration, 'Firebase credentials must contain valid service account JSON.', cause: nil
  end
end
