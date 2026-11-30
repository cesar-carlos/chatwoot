# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::InteractiveButtons
  include Custom::Whatsapp::EvolutionGo::InteractiveValidation

  TARGETS = { 'reply' => :id, 'url' => :url, 'call' => :phoneNumber, 'copy' => :copyCode }.freeze

  def self.validate!(buttons)
    new.validate!(buttons)
  end

  def validate!(buttons)
    array!(buttons, 'buttons')
    buttons.each { |button| validate_button!(button) }
    types = buttons.map { |button| button.with_indifferent_access[:type] }
    return unless types.include?('reply')

    invalid!('Reply buttons cannot be mixed with link, call or copy buttons') unless types.uniq == ['reply']
    invalid!('A message or card supports at most 3 reply buttons') if buttons.length > 3
    unique!(buttons.map { |button| button.with_indifferent_access[:id] }, 'Reply button IDs')
  end

  private

  def validate_button!(raw)
    button = object!(raw, %i[type displayText id url phoneNumber copyCode], 'button')
    target = TARGETS[button[:type]]
    invalid!('Unsupported button type') unless target
    invalid!('Button contains fields for another button type') if (button.keys - %w[type displayText] - [target.to_s]).any?
    text!(button[:displayText], 'Button label', limit: 20)
    text!(button[target], "Button #{target}")
    url!(button[target], 'Button URL') if target == :url
    return unless target == :phoneNumber

    invalid!('Call button requires an international phone number') unless button[target].match?(/\A\+?[1-9]\d{6,14}\z/)
  end
end
