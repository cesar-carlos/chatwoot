# frozen_string_literal: true

# Administrative classification without contact callbacks or integration events.
class Custom::Contacts::SilentLabelChange
  OPERATIONS = %w[add remove replace].freeze

  def initialize(contact:, operation:, source: nil, destination: nil)
    @contact = contact
    @operation = operation
    @source = source
    @destination = destination
  end

  def perform
    validate!
    @contact.reload.with_lock do
      titles = @contact.label_list.to_a
      return :unchanged if @operation != 'add' && titles.exclude?(@source)

      desired = titles.dup
      desired.delete(@source) unless @operation == 'add'
      desired |= [@destination] unless @operation == 'remove'
      return :unchanged if desired.sort == titles.sort

      Custom::Contacts::SilentLabels.change(@contact, add: desired - titles, remove: titles - desired)
      :changed
    end
  end

  private

  def validate!
    raise ArgumentError, 'Invalid operation.' unless OPERATIONS.include?(@operation)

    required = { 'add' => [@destination], 'remove' => [@source], 'replace' => [@source, @destination] }.fetch(@operation)
    raise ArgumentError, 'A label is required.' if required.any?(&:blank?)

    raise ArgumentError, 'Labels must differ.' if @operation == 'replace' && @source == @destination
  end
end
