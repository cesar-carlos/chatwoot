# frozen_string_literal: true

class Custom::Whatsapp::EvolutionGo::PollVoteFreshness
  def self.verify!(body, expected)
    return if expected.blank?

    votes = body.is_a?(Hash) ? body['votes'] : nil
    return if votes.is_a?(Array) && votes.any? { |vote| current?(vote, expected.with_indifferent_access) }

    raise Custom::Whatsapp::EvolutionGo::PollResultsSync::ResultsPending, 'Poll results do not include the triggering vote yet'
  end

  def self.current?(vote, expected)
    return false unless vote.is_a?(Hash)

    return matching_id?(vote, expected) unless expected[:voter].present? && expected.values_at(:timestamp_ms, :timestamp).any?(&:present?)
    return false unless vote['voterJid'] == expected[:voter]

    fresh_timestamp?(vote, expected)
  rescue ArgumentError, TypeError
    false
  end

  def self.fresh_timestamp?(vote, expected)
    actual = Time.iso8601(vote['votedAt'].to_s)
    actual = Time.at(actual.to_i).utc if expected[:timestamp_ms].blank?
    expected_time = vote_time(expected)
    actual > expected_time || (actual == expected_time && matching_id?(vote, expected))
  end

  def self.vote_time(expected)
    milliseconds = expected[:timestamp_ms]
    return Time.at(Rational(Integer(milliseconds.to_s, 10), 1000)).utc if milliseconds.present?

    Time.at(Integer(expected[:timestamp].to_s, 10)).utc
  end

  def self.matching_id?(vote, expected)
    expected[:id].present? && vote['voteMessageId'] == expected[:id]
  end
  private_class_method :current?, :fresh_timestamp?, :vote_time, :matching_id?
end
