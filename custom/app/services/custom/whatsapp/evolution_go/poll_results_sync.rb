# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::PollResultsSync
  ATTRIBUTE = 'evolution_go_poll_results'
  class ResultsPending < StandardError; end

  def self.eligible?(message)
    data = message.content_attributes['evolution_go_interactive']
    message.outgoing? && !message.private? && !message.content_attributes['deleted'] &&
      message.source_id.present? && data.is_a?(Hash) && data['type'] == 'poll'
  end

  def initialize(message:)
    @message = message
  end

  def perform(expected_vote: nil, allow_unavailable: false)
    # Serialize fetching as well as persistence so a slower request cannot replace newer totals.
    @message.with_lock do
      next unless self.class.eligible?(@message)

      results = Custom::Whatsapp::EvolutionGo::PollResults.new(message: @message, expected_vote: expected_vote).perform.deep_stringify_keys
      next results if allow_unavailable && !results['available']
      raise ResultsPending, 'Evolution Go has not persisted poll results yet' unless results['available']

      attributes = @message.content_attributes
      previous = attributes[ATTRIBUTE] || {}
      next previous if previous.except('revision') == results

      results['revision'] = previous['revision'].to_i + 1
      @message.update!(content_attributes: attributes.merge(ATTRIBUTE => results))
      results
    end
  end
end
