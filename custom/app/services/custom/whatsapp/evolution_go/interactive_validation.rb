# frozen_string_literal: true

module Custom::Whatsapp::EvolutionGo::InteractiveValidation
  private

  def invalid!(message)
    raise Custom::Whatsapp::EvolutionGo::ApiError, message
  end

  def object!(value, keys, name)
    invalid!("#{name} must be an object") unless value.is_a?(Hash)
    value = value.with_indifferent_access
    invalid!("#{name} contains unsupported fields") if (value.keys - keys.map(&:to_s)).any?
    value
  end

  def text!(value, name, limit: nil)
    invalid!("#{name} must be a non-empty string") unless value.is_a?(String) && value.strip.present?
    invalid!("#{name} exceeds #{limit} characters") if limit && value.length > limit
  end

  def optional_text!(value, name, limit: nil)
    text!(value, name, limit: limit) unless value.nil?
  end

  def array!(value, name, minimum: 1)
    invalid!("#{name} must contain at least #{minimum} items") unless value.is_a?(Array) && value.length >= minimum
  end

  def url!(value, name)
    text!(value, name)
    uri = URI.parse(value)
    invalid!("#{name} must be an absolute HTTP(S) URL without credentials") unless
      %w[http https].include?(uri.scheme) && uri.host.present? && uri.userinfo.nil?
  rescue URI::InvalidURIError
    invalid!("#{name} must be a valid HTTP(S) URL")
  end

  def unique!(values, name)
    invalid!("#{name} must be unique") unless values.uniq.length == values.length
  end
end
