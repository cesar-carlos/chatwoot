# frozen_string_literal: true

module Custom::Whatsapp::EvolutionGo::NativeFlowReply
  module_function

  def body(message)
    response = field(message, 'interactiveResponseMessage')
    return unless response.is_a?(Hash)

    flow = field(response, 'nativeFlowResponseMessage') ||
           field(field(response, 'interactiveResponseMessage'), 'nativeFlowResponseMessage')
    params = parse_params(field(flow, 'paramsJSON'))
    text = field(field(response, 'body'), 'text')
    [params['display_text'], text, params['id'], params['selected_row_id']]
      .find { |value| value.is_a?(String) && value.present? }
  end

  def field(value, key)
    Custom::Whatsapp::EvolutionGo::FieldDig.dig_field(value, key) if value.is_a?(Hash)
  end

  def parse_params(value)
    return {} unless value.is_a?(String)

    parsed = JSON.parse(value)
    parsed.is_a?(Hash) ? parsed : {}
  rescue JSON::ParserError
    {} # The visible response body may still be usable when native parameters are malformed.
  end
end
