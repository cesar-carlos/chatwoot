# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::InteractiveMessage
  include Custom::Whatsapp::EvolutionGo::InteractiveValidation

  ATTRIBUTE = 'evolution_go_interactive'
  FIELDS = {
    'buttons' => %i[type title footer buttons],
    'list' => %i[type title footerText buttonText sections],
    'carousel' => %i[type footer cards],
    'poll' => %i[type options maxAnswer]
  }.freeze
  BODY_FIELDS = { 'buttons' => :description, 'list' => :description, 'carousel' => :body, 'poll' => :question }.freeze

  attr_reader :data

  def initialize(content:, data:)
    @content = content
    @data = data
  end

  def validate!
    invalid!('Interactive message must be an object') unless data.is_a?(Hash)
    @data = data.with_indifferent_access
    fields = FIELDS[data[:type]]
    invalid!('Unsupported interactive message type') unless fields
    object!(data, fields, 'Interactive message')
    text!(@content, 'Message body')
    optional_text!(data[:title], 'Title', limit: 60)
    optional_text!(data[:footer] || data[:footerText], 'Footer', limit: 60)
    public_send("validate_#{data[:type]}!")
    self
  end

  def payload
    data.except(:type).merge(BODY_FIELDS.fetch(data[:type]) => @content)
  end

  def validate_buttons!
    Custom::Whatsapp::EvolutionGo::InteractiveButtons.validate!(data[:buttons])
  end

  def validate_list!
    text!(data[:buttonText], 'List button label', limit: 20)
    array!(data[:sections], 'List sections')
    ids = data[:sections].flat_map { |section| validate_section!(section) }
    unique!(ids, 'List row IDs')
  end

  def validate_carousel!
    array!(data[:cards], 'Carousel cards')
    data[:cards].each { |card| validate_card!(card) }
  end

  def validate_poll!
    array!(data[:options], 'Poll options', minimum: 2)
    data[:options].each { |option| text!(option, 'Poll option') }
    unique!(data[:options], 'Poll options')
    maximum = data[:maxAnswer]
    return if maximum.nil?
    return if maximum.is_a?(Integer) && maximum.between?(1, data[:options].length)

    invalid!('maxAnswer must be an integer between 1 and the number of options')
  end

  private

  def validate_section!(raw)
    section = object!(raw, %i[title rows], 'List section')
    text!(section[:title], 'Section title', limit: 24)
    array!(section[:rows], 'List rows')
    section[:rows].map do |raw_row|
      row = object!(raw_row, %i[title description rowId], 'List row')
      text!(row[:title], 'Row title', limit: 24)
      text!(row[:rowId], 'Row ID')
      optional_text!(row[:description], 'Row description', limit: 72)
      row[:rowId]
    end
  end

  def validate_card!(raw)
    card = object!(raw, %i[header body footer buttons], 'Carousel card')
    body = object!(card[:body], [:text], 'Card body')
    text!(body[:text], 'Card body text')
    optional_text!(card[:footer], 'Card footer', limit: 60)
    validate_header!(card[:header]) if card.key?(:header)
    Custom::Whatsapp::EvolutionGo::InteractiveButtons.validate!(card[:buttons]) if card.key?(:buttons)
  end

  def validate_header!(raw)
    header = object!(raw, %i[title subtitle imageUrl videoUrl], 'Card header')
    optional_text!(header[:title], 'Card title', limit: 60)
    optional_text!(header[:subtitle], 'Card subtitle')
    invalid!('A card cannot contain both image and video') if header.key?(:imageUrl) && header.key?(:videoUrl)
    %i[imageUrl videoUrl].each { |key| url!(header[key], "Card #{key}") if header.key?(key) }
  end
end
