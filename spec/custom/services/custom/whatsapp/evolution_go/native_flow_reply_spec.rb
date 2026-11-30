# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::NativeFlowReply do
  it 'extracts quick reply labels from the Go oneof wrapper' do
    message = { 'interactiveResponseMessage' => { 'InteractiveResponseMessage' => {
      'NativeFlowResponseMessage' => { 'paramsJSON' => '{"id":"sales","display_text":"Sales"}' }
    } } }
    expect(described_class.body(message)).to eq('Sales')
  end

  it 'uses a selected row ID when the response has no display text' do
    message = { 'interactiveResponseMessage' => { 'nativeFlowResponseMessage' => {
      'paramsJSON' => '{"selected_row_id":"product-1"}'
    } } }
    expect(described_class.body(message)).to eq('product-1')
  end

  ['invalid', '[]', 'null', '{"display_text":{}}'].each do |params|
    it "uses the visible body with malformed or unusable parameters #{params}" do
      message = { 'interactiveResponseMessage' => { 'body' => { 'text' => 'Sales' },
                                                    'nativeFlowResponseMessage' => { 'paramsJSON' => params } } }
      expect(described_class.body(message)).to eq('Sales')
    end
  end

  it 'does not invent text from an invalid response' do
    expect(described_class.body('interactiveResponseMessage' => { 'body' => [], 'nativeFlowResponseMessage' => 'invalid' })).to be_nil
  end
end
