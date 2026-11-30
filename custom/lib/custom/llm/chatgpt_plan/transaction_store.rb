require 'json'

# The caller supplies a dedicated Redis connection. MULTI makes consumption
# atomic across Rails workers. No durable tokens belong in this transient store.
class Custom::Llm::ChatgptPlan::TransactionStore
  def initialize(redis:)
    @redis = redis
  end

  def write(key, value, expires_in:)
    @redis.set(key, JSON.generate(value), ex: expires_in)
  end

  def take(key)
    value = @redis.multi do |transaction|
      transaction.get(key)
      transaction.del(key)
    end.first
    JSON.parse(value, symbolize_names: true) if value
  end
end
