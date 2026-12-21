# frozen_string_literal: true

# The same WhatsApp ID can reach both the open and reply paths. Keep provider
# acceptance separate from Chatwoot delivery receipts and agent read timestamps.
class Custom::Whatsapp::EvolutionGo::MarkReadTracker
  PENDING_TTL = 15.minutes.to_i
  ACCEPTED_TTL = 1.day.to_i

  attr_reader :token

  def initialize(channel, token = SecureRandom.uuid)
    @prefix = "evolution_go:mark_read:#{channel.id}:#{channel.provider_config['instance_name']}"
    @token = token
  end

  def reserve(ids)
    results = Redis::Alfred.pipelined do |pipe|
      ids.each { |id| pipe.set(key(id), token, nx: true, ex: PENDING_TTL) }
    end
    ids.zip(results).filter_map { |id, acquired| id if acquired }
  end

  def owned(ids)
    owners = Redis::Alfred.with { |redis| redis.mget(*ids.map { |id| key(id) }) }
    ids.zip(owners).filter_map { |id, owner| id if owner == token }
  end

  def accept(ids)
    Redis::Alfred.pipelined do |pipe|
      ids.each { |id| pipe.set(key(id), 'accepted', ex: ACCEPTED_TTL) }
    end
  end

  def release(ids)
    ids.each { |id| Redis::Alfred.delete_if_equals(key(id), token) }
  end

  private

  def key(id)
    "#{@prefix}:#{Digest::SHA256.hexdigest(id)}"
  end
end
