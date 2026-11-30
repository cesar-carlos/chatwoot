require 'spec_helper'
require 'json'
module Custom; end
module Custom::Llm; end
require_relative '../../../../../../custom/lib/custom/llm/chatgpt_plan'
require_relative '../../../../../../custom/lib/custom/llm/chatgpt_plan/sse_parser'

RSpec.describe Custom::Llm::ChatgptPlan::SseParser do
  it 'handles fragmented UTF-8, CRLF and multiple events' do
    events = []
    parser = described_class.new { |event| events << event }
    input = "data: #{JSON.generate(type: 'response.output_text.delta', delta: 'Olá')}\r\n\r\ndata: [DONE]\n\n"
    input.bytes.each { |byte| parser.feed(byte.chr) }
    parser.finish
    expect(events).to eq([{ 'type' => 'response.output_text.delta', 'delta' => 'Olá' }])
  end

  it 'rejects truncated frames' do
    parser = described_class.new { nil }
    parser.feed('data: {')
    expect { parser.finish }.to raise_error(Custom::Llm::ChatgptPlan::InvalidResponse)
  end
end
