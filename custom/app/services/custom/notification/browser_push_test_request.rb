class Custom::Notification::BrowserPushTestRequest
  # Longer than the ten-minute browser resume window, including a request in flight.
  RETENTION = 1.hour.to_i
  PROCESSING = 'processing'.freeze

  def initialize(user, subscription, request_id)
    @user = user
    @subscription = subscription
    @key = "browser-push-test-request:#{user.id}:#{request_id}" if request_id
  end

  def perform
    cached = Redis::Alfred.get(@key) if @key
    return replay(cached) if cached
    return [{}, :too_many_requests] unless allowed?

    return replay(Redis::Alfred.get(@key)) if @key && !Redis::Alfred.set(@key, PROCESSING, nx: true, ex: RETENTION)

    body, status = deliver
    Redis::Alfred.setex(@key, [body, status].to_json, RETENTION) if @key
    [body, status]
  end

  private

  def replay(value)
    return [{ accepted: false }, :conflict] if value.nil? || value == PROCESSING

    JSON.parse(value)
  end

  def deliver
    result = Notification::PushTestService.new(user: @user, subscription_ids: [@subscription.id]).perform.first
    return [{}, 404] unless result

    accepted = result[:status] == :success
    [result.slice(:message, :test_tag).merge(accepted: accepted), accepted ? 200 : 502]
  end

  def allowed?
    key = "browser-push-test:#{@user.id}"
    count = Redis::Alfred.incr(key)
    Redis::Alfred.expire(key, 60) if count == 1
    count <= 3
  end
end
