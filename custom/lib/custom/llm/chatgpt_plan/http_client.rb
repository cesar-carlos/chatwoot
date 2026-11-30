require 'net/http'
require 'json'

# Fixed destinations, no redirects/retries, no request/response logging.
class Custom::Llm::ChatgptPlan::HttpClient
  MAX_BYTES = 4 * 1024 * 1024

  def initialize(configuration: Custom::Llm::ChatgptPlan::Configuration.new)
    @configuration = configuration
  end

  def token(fields)
    fields = fields.merge(client_id: @configuration.client_id, resource: 'https://api.openai.com/v1')
    fields[:client_secret] = @configuration.client_secret if @configuration.token_auth_method == 'client_secret_post'
    result = request('https://auth.openai.com/api/accounts/oauth/token', form: fields)
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Invalid token response' unless result.is_a?(Hash)

    result
  end

  def jwks
    request('https://auth.openai.com/.well-known/jwks.json')
  end

  def models(access_token)
    result = request('https://api.openai.com/v1/models', token: access_token)
    catalog = result.is_a?(Hash) ? result['models'] : nil
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Invalid model catalog' unless catalog.is_a?(Array) && catalog.all?(Hash)

    catalog.select { |model| model['visibility'] == 'list' && model['slug'].is_a?(String) && !model['slug'].empty? }
  end

  def revoke(refresh_token)
    fields = { token: refresh_token, token_type_hint: 'refresh_token', client_id: @configuration.client_id }
    fields[:client_secret] = @configuration.client_secret if @configuration.token_auth_method == 'client_secret_post'
    request(revocation_endpoint, form: fields, empty: true)
  end

  def stream(access_token, body, &)
    parser = Custom::Llm::ChatgptPlan::SseParser.new(&)
    request('https://api.openai.com/v1/responses', token: access_token, json: body) { |chunk| parser.feed(chunk) }
    parser.finish
  end

  private

  def revocation_endpoint
    discovery = request('https://auth.openai.com/.well-known/openid-configuration')
    unless discovery.is_a?(Hash) && discovery['revocation_endpoint'].is_a?(String)
      raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid revocation discovery'
    end

    endpoint = URI(discovery.fetch('revocation_endpoint'))
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid revocation endpoint' unless endpoint.scheme == 'https' &&
                                                                                      endpoint.host == 'auth.openai.com' && !endpoint.userinfo

    endpoint.to_s
  rescue URI::InvalidURIError
    raise Custom::Llm::ChatgptPlan::Unavailable, 'Invalid revocation endpoint'
  end

  def request(url, form: nil, token: nil, json: nil, empty: false, &)
    @configuration.ensure_ready!
    uri = URI(url)
    req = form || json ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
    req['Authorization'] = "Bearer #{token}" if token
    req.set_form_data(form) if form
    authenticate_client(req) if form
    if json
      req['Content-Type'] = 'application/json'
      req.body = JSON.generate(json)
    end
    perform(uri, req, empty: empty, &)
  end

  def authenticate_client(req)
    return unless @configuration.token_auth_method == 'client_secret_basic'

    req.basic_auth(@configuration.client_id, @configuration.client_secret)
  end

  def perform(uri, req, empty:, &block)
    data = +''
    bytes = 0
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30, write_timeout: 10) do |http|
      http.max_retries = 0
      http.request(req) do |response|
        reject_response!(response) unless response.is_a?(Net::HTTPSuccess)

        response.read_body do |chunk|
          bytes += chunk.bytesize
          check_limits!(bytes, started)

          block ? yield(chunk) : data << chunk
        end
      end
    end
    JSON.parse(data) unless block || empty
  rescue JSON::ParserError, IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError
    raise Custom::Llm::ChatgptPlan::Unavailable, 'ChatGPT request could not be completed'
  end

  def check_limits!(bytes, started)
    raise Custom::Llm::ChatgptPlan::InvalidResponse, 'Response limit exceeded' if bytes > MAX_BYTES
    raise Custom::Llm::ChatgptPlan::Unavailable, 'ChatGPT request timed out' if Process.clock_gettime(Process::CLOCK_MONOTONIC) - started > 90
  end

  def reject_response!(response)
    body = +''
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    response.read_body do |chunk|
      check_limits!(body.bytesize + chunk.bytesize, started)
      body << chunk
    end
    parsed = begin
      JSON.parse(body)
    rescue JSON::ParserError
      {}
    end
    error = parsed.is_a?(Hash) ? parsed['error'] : nil
    code = error.is_a?(Hash) ? error['code'] : error
    code = nil unless code.is_a?(String) && code.match?(/\A[a-z_]{1,100}\z/)
    raise Custom::Llm::ChatgptPlan::RemoteError.new(response.code, code)
  end
end
