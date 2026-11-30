# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::PollResults
  def initialize(message:, expected_vote: nil)
    @message = message
    @expected_vote = expected_vote
  end

  def perform
    data = validate_message!
    client = Custom::Whatsapp::EvolutionGo::ApiClient.for_channel(@message.inbox.channel)
    response = client.poll_results(@message.source_id)
    return { available: false } if unavailable?(response)

    Custom::Whatsapp::EvolutionGo::ApiClient.raise_unless_success!(response, 'Unable to load poll results')
    Custom::Whatsapp::EvolutionGo::PollVoteFreshness.verify!(response.parsed_response, @expected_vote)
    normalized_results(response.parsed_response, data['options'])
  end

  private

  def validate_message!
    data = @message.content_attributes['evolution_go_interactive']
    valid_poll = data.is_a?(Hash) && data['type'] == 'poll'
    return data if @message.outgoing? && !@message.private? && valid_poll && @message.source_id.present?

    raise Custom::Whatsapp::EvolutionGo::ApiError, 'A sent interactive poll is required'
  end

  def unavailable?(response)
    response.code == 404 && response.parsed_response.is_a?(Hash) && response.parsed_response['error'] == 'No votes found for this poll'
  end

  def normalized_results(body, options)
    validate_results!(body)
    counts = options.map { |option| body['optionCounts'].fetch(Digest::SHA256.hexdigest(option), 0) }
    unless (counts + [body['totalVotes']]).all? { |count| count.is_a?(Integer) && count >= 0 }
      raise Custom::Whatsapp::EvolutionGo::ApiError, 'Invalid poll counts'
    end

    { available: true, total_votes: active_voters(body), options: options.zip(counts).map { |name, count| { name: name, count: count } } }
  end

  def active_voters(body)
    # Older responses without individual votes retain their aggregate contract.
    return body['totalVotes'] unless body.key?('votes')

    votes = body['votes']
    unless votes.is_a?(Array) && votes.all? { |vote| vote.is_a?(Hash) && vote['selectedOptions'].is_a?(Array) }
      raise Custom::Whatsapp::EvolutionGo::ApiError, 'Invalid poll votes'
    end

    votes.count { |vote| vote['selectedOptions'].any? }
  end

  def validate_results!(body)
    return if body.is_a?(Hash) && body['pollMessageId'] == @message.source_id && body['optionCounts'].is_a?(Hash)

    raise Custom::Whatsapp::EvolutionGo::ApiError, 'Invalid poll results'
  end
end
