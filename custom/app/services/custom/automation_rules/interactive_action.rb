# frozen_string_literal: true

class Custom::AutomationRules::InteractiveAction
  NAME = 'send_evolution_go_interactive'
  TEXT_FIELDS = %w[title subtitle description footer footerText buttonText displayText text options].freeze

  def self.validate!(params)
    unless params.is_a?(Array) && params.size == 1 && params.first.is_a?(Hash)
      raise Custom::Whatsapp::EvolutionGo::ApiError, 'Interactive action requires one message object'
    end

    message = params.first.with_indifferent_access
    raise Custom::Whatsapp::EvolutionGo::ApiError, 'Unsupported interactive action fields' unless (message.keys - %w[content interactive]).empty?

    Custom::Whatsapp::EvolutionGo::InteractiveMessage.new(content: message[:content], data: message[:interactive]).validate!
    message
  end

  def initialize(rule:, conversation:)
    @rule = rule
    @conversation = conversation
  end

  def perform(params)
    payload = self.class.validate!(params)
    channel = @conversation.inbox.channel
    unless channel.is_a?(Channel::Whatsapp) && channel.provider == 'evolution_go'
      Rails.logger.info("[AutomationRules] Skipped Evolution Go interactive action rule=#{@rule.id} inbox=#{@conversation.inbox_id}")
      return
    end

    content = render(payload[:content])
    interactive = render_text_fields(payload[:interactive])
    self.class.validate!([{ content: content, interactive: interactive }])
    # Message's Liquidable callback renders the original body once and protects code blocks.
    Messages::MessageBuilder.new(nil, @conversation, {
                                   content: payload[:content], private: false,
                                   content_attributes: { automation_rule_id: @rule.id, evolution_go_interactive: interactive }
                                 }).perform
  end

  private

  def render(text)
    Custom::Liquid::MessageContentRenderer.render(text, conversation: @conversation, executed_by: @rule)
  end

  # Render presentation text only: reply IDs, URLs, phone numbers and copy codes are stable data.
  def render_text_fields(value, field = nil)
    case value
    when Hash
      value.to_h { |key, child| [key, render_text_fields(child, key.to_s)] }
    when Array
      value.map { |child| render_text_fields(child, field) }
    when String
      TEXT_FIELDS.include?(field) ? render(value) : value
    else
      value
    end
  end
end
