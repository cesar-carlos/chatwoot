# frozen_string_literal: true

# FORK: run RubyLLM chats with account OpenAI hook key (BYOK) when available.
module Custom::Llm::BaseAiService
  def chat(model: @model, temperature: @temperature, thinking: nil, feature: @llm_feature, **)
    if @run.respond_to?(:personal_chatgpt?) && @run.personal_chatgpt?
      service = @run.personal_chatgpt_service
      service.ensure_api_dependencies!
      @llm_credential = { source: :chatgpt }
      return Custom::Llm::ChatgptPlan::Chat.new(service: service, failure_class: Captain::Copilot::LimitExceededError)
    end

    options = Captain::ResponsesConfig.options(model: model, temperature: temperature, feature: feature)
    thinking ||= options[:thinking]
    llm_chat = open_llm_chat(model: model, options: options, **)
    llm_chat.with_thinking(**thinking) if thinking
    return llm_chat if omit_llm_temperature?(options, thinking)

    llm_chat.with_temperature(options[:temperature])
  end

  def llm_credential
    @llm_credential
  end

  private

  def open_llm_chat(model:, options:, **)
    kwargs = { model: model, **options.slice(:protocol), ** }
    context = @llm_ruby_context || account_ruby_llm_context
    # FORK: account OpenAI BYOK uses a keyed RubyLLM context
    return context.chat(**kwargs) if context

    RubyLLM.chat(**kwargs)
  end

  def omit_llm_temperature?(options, thinking)
    options[:temperature].nil? || (thinking && thinking[:effort] != :none)
  end

  def with_account_llm_credential
    @llm_credential, context = Custom::Llm::AccountCredential.build_context(llm_account_for_credential)
    previous_context = @llm_ruby_context
    @llm_ruby_context = context
    yield
  ensure
    @llm_ruby_context = previous_context
  end

  def account_ruby_llm_context
    account = llm_account_for_credential
    return if account.blank?

    @llm_credential, context = Custom::Llm::AccountCredential.build_context(account)
    context
  end

  def llm_account_for_credential
    @account || @llm_account || @assistant&.account
  end
end
