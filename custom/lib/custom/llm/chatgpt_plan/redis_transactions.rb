class Custom::Llm::ChatgptPlan::RedisTransactions
  def write(key, value, expires_in:)
    Redis::Alfred.with { |redis| Custom::Llm::ChatgptPlan::TransactionStore.new(redis: redis).write(key, value, expires_in: expires_in) }
  end

  def take(key)
    Redis::Alfred.with { |redis| Custom::Llm::ChatgptPlan::TransactionStore.new(redis: redis).take(key) }
  end
end
