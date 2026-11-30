# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Automation interactive actions', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/automation_rules" }
  let(:interactive) { { type: 'poll', options: %w[Yes No], maxAnswer: 1 } }
  let(:payload) do
    {
      name: 'Interactive welcome', event_name: 'conversation_created',
      conditions: [{ attribute_key: 'status', filter_operator: 'equal_to', values: ['open'], query_operator: nil }],
      actions: [{ action_name: 'send_evolution_go_interactive', action_params: [{ content: 'Choose', interactive: interactive }] }]
    }
  end

  [
    { type: 'buttons', buttons: [{ type: 'reply', displayText: 'Sales', id: 'sales' }] },
    { type: 'buttons', buttons: [{ type: 'url', displayText: 'Site', url: 'https://example.org' },
                                 { type: 'call', displayText: 'Call', phoneNumber: '+5511999999999' },
                                 { type: 'copy', displayText: 'Copy', copyCode: 'CODE' }] },
    { type: 'list', buttonText: 'Open', sections: [{ title: 'Support', rows: [{ title: 'Sales', rowId: 'sales' }] }] },
    { type: 'carousel', cards: [{ header: { imageUrl: 'https://example.org/image.png' }, body: { text: 'Offer' } }] },
    { type: 'poll', options: %w[Yes No], maxAnswer: 2 }
  ].each do |data|
    it "preserves #{data[:type]} through create, update and clone" do
      payload[:actions][0][:action_params][0][:interactive] = data
      post url, params: payload, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:success)
      rule = account.automation_rules.last
      expect(rule.actions.first['action_params'].first['interactive']).to eq(data.deep_stringify_keys)
      patch "#{url}/#{rule.id}", params: payload.merge(name: 'Edited'), headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:success)
      expect(rule.reload.name).to eq('Edited')
      post "#{url}/#{rule.id}/clone", params: { automation_rule_id: rule.id }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:success)
      expect(account.automation_rules.last.actions).to eq(rule.actions)
    end
  end

  it 'returns 422 for invalid nested payload and does not create a rule' do
    payload[:actions][0][:action_params][0][:interactive][:options] = ['Only one']
    expect { post url, params: payload, headers: admin.create_new_auth_token, as: :json }.not_to change(AutomationRule, :count)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'does not overwrite an existing rule with invalid data' do
    post url, params: payload, headers: admin.create_new_auth_token, as: :json
    rule = account.automation_rules.last
    original = rule.actions
    payload[:actions][0][:action_params] = ['bad']
    patch "#{url}/#{rule.id}", params: payload, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(rule.reload.actions).to eq(original)
  end

  it 'rejects another account administrator' do
    outsider = create(:user, account: create(:account), role: :administrator)
    post url, params: payload, headers: outsider.create_new_auth_token, as: :json
    expect(response).not_to have_http_status(:success)
  end
end
