require 'spec_helper'

module Custom; end
module Custom::Llm; end
require_relative '../../../../../custom/lib/custom/llm/chatgpt_plan'

require_relative '../../../../../custom/lib/custom/llm/chatgpt_plan/selection'
require_relative '../../../../../custom/lib/custom/llm/chatgpt_plan/responses'

RSpec.describe Custom::Llm::ChatgptPlan do
  let(:request) do
    { provider: 'chatgpt', account_id: 1, user_id: 2, operation: 'summarize', context: { member: true, connected: true } }
  end
  let(:selection) { described_class::Selection.new(enabled: true, approved: true, participants: [[1, 2]]) }

  it 'defaults to disabled without affecting an explicitly selected API' do
    disabled = described_class::Selection.new
    expect(disabled.resolve(**request, provider: 'api')).to eq(:api)
    expect { disabled.resolve(**request) }.to raise_error(described_class::Unavailable)
  end

  it 'requires approval independently of the pilot list' do
    pending = described_class::Selection.new(enabled: true, participants: [[1, 2]])
    expect { pending.resolve(**request) }.to raise_error(described_class::Unavailable)
  end

  it 'selects the personal connection for an eligible manual operation' do
    expect(selection.resolve(**request)).to eq(:chatgpt)
  end

  [{ account_id: 3 }, { user_id: 3 }, { context: { member: false, connected: true } }, { context: { member: true, connected: false } },
   { operation: 'embedding' }, { operation: 'automation' }, { operation: 'automation' }].each do |override|
    it "rejects #{override} without a paid fallback" do
      expect { selection.resolve(**request, **override) }.to raise_error(described_class::Unavailable)
    end
  end

  it 'rejects an unknown provider' do
    expect { selection.resolve(**request, provider: 'other') }.to raise_error(ArgumentError)
  end

  def generate(events)
    transport = lambda do |**body, &emit|
      expect(body).to eq(model: 'eligible-model', input: [{ role: 'user', content: 'test' }], store: false, stream: true)
      events.each(&emit)
    end
    described_class::Responses.new(transport: transport).generate(
      model: 'eligible-model', input: [{ role: 'user', content: 'test' }]
    )
  end

  it 'returns text only after the terminal completion event' do
    result = generate([{ 'type' => 'response.output_text.delta', 'delta' => 'Hello' }, { 'type' => 'response.completed' }])
    expect(result).to eq(message: 'Hello', provider: 'chatgpt')
  end

  %w[response.failed response.incomplete error].each do |type|
    it "rejects partial output on #{type}" do
      expect do
        generate([{ 'type' => 'response.output_text.delta', 'delta' => 'Partial' }, { 'type' => type }])
      end.to raise_error(described_class::InvalidResponse)
    end
  end

  it 'rejects a truncated stream' do
    expect { generate([]) }.to raise_error(described_class::InvalidResponse)
  end
end
