require 'rails_helper'

RSpec.describe Captain::ChatGenerationRecorder do
  subject(:recorder) { Class.new { include Captain::ChatGenerationRecorder }.new }

  let(:run) { instance_double(CopilotRun) }

  it 'does not emit an API-priced generation for a personal ChatGPT response' do
    provider = instance_double(Custom::Llm::ChatgptPlan::Provider, slug: 'chatgpt')
    chat = instance_double(Custom::Llm::ChatgptPlan::Chat, provider: provider)
    expect(Rails.logger).to receive(:info).with('[ChatGPT] provider=chatgpt status=completed')
    recorder.send(:record_llm_generation, chat, RubyLLM::Message.new(role: :assistant, content: 'Done'))
  end

  describe '#record_generation_cost' do
    it 'records the provider-reported cost for an assistant message' do
      cost = instance_double(RubyLLM::Cost, total: BigDecimal('0.0123'))
      message = instance_double(RubyLLM::Message, role: :assistant, cost: cost)

      expect(run).to receive(:record_cost!).with(BigDecimal('0.0123'))

      recorder.send(:record_generation_cost, run, message)
    end

    it 'marks the total incomplete when the message cost is unavailable' do
      message = instance_double(RubyLLM::Message, role: :assistant)
      allow(message).to receive(:cost).and_raise(RubyLLM::ModelRegistryError, 'pricing unavailable')

      expect(run).to receive(:record_cost!).with(nil)

      recorder.send(:record_generation_cost, run, message)
    end
  end
end
