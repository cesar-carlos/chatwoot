require 'rails_helper'

RSpec.describe 'Incremental label API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }

  malformed_changes = [nil, [], 'invalid', { add: 'invalid' }, { add: [123] }, { add: [''] }, { unknown: [] }]

  [:contact, :conversation].each do |factory|
    context "with #{factory} labels" do
      let(:record) { create(factory, account: account) }
      let(:record_id) { factory == :conversation ? record.display_id : record.id }
      let(:url) { "/api/v1/accounts/#{account.id}/#{factory.to_s.pluralize}/#{record_id}/labels" }

      it 'merges independent edits and returns the authoritative list' do
        record.add_labels(['existing'])
        post url, params: { label_changes: { add: ['first'], remove: [] } }, headers: agent.create_new_auth_token, as: :json
        expect(response).to have_http_status(:success)
        post url, params: { label_changes: { add: ['second'], remove: ['existing'] } }, headers: agent.create_new_auth_token, as: :json
        expect(response).to have_http_status(:success)
        expect(response.parsed_body['payload']).to contain_exactly('first', 'second')
      end

      it 'keeps the legacy full replacement contract' do
        record.add_labels(['old'])
        post url, params: { labels: ['replacement'] }, headers: agent.create_new_auth_token, as: :json
        expect(response).to have_http_status(:success)
        expect(record.reload.label_list).to eq(['replacement'])
      end

      malformed_changes.each do |invalid|
        it "rejects malformed changes #{invalid.inspect}" do
          post url, params: { label_changes: invalid }, headers: agent.create_new_auth_token, as: :json
          expect(response).to have_http_status(:unprocessable_entity)
          expect(record.reload.label_list).to be_empty
        end
      end

      it 'rejects ambiguous replacement and incremental requests' do
        post url, params: { labels: [], label_changes: { add: ['new'] } }, headers: agent.create_new_auth_token, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it 'rejects unauthenticated requests' do
        post url, params: { label_changes: { add: ['new'] } }, as: :json
        expect(response).to have_http_status(:unauthorized)
      end

      it 'does not allow another account member to edit labels' do
        outsider = create(:user, account: create(:account))
        post url, params: { label_changes: { add: ['new'] } }, headers: outsider.create_new_auth_token, as: :json
        expect(response).to have_http_status(:unauthorized)
        expect(record.reload.label_list).to be_empty
      end
    end
  end
end
