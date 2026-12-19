require 'rails_helper'

RSpec.describe Custom::Conversations::CableRecipients do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:team) { create(:team, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, team: team, assignee: nil) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact_token) { conversation.contact_inbox.pubsub_token }
  let(:tokens) { [contact_token, admin.pubsub_token, agent.pubsub_token] }
  let(:data) { { account_id: account.id, conversation_id: conversation.display_id } }

  before do
    create(:inbox_member, inbox: inbox, user: agent)
    role = create(:custom_role, account: account, permissions: %w[conversation_team_unassigned_manage conversation_participating_manage])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
  end

  it 'applies the union of team and participation access to queued messages' do
    expect(described_class.for_delivery(tokens, 'message.created', data, nil)).to contain_exactly(contact_token, admin.pubsub_token)
    membership = create(:team_member, team: team, user: agent)
    expect(described_class.for_delivery(tokens, 'message.created', data, nil)).to match_array(tokens)
    membership.destroy!
    create(:conversation_participant, conversation: conversation, user: agent)
    expect(described_class.for_delivery(tokens, 'message.created', data, nil)).to match_array(tokens)
  end

  it 'removes user recipients when the conversation cannot be resolved in this account' do
    missing = data.merge(conversation_id: -1)
    expect(described_class.for_delivery(tokens, 'message.updated', missing, nil)).to eq([contact_token])
  end

  it 'excludes a user whose account membership was removed while the event was queued' do
    recipients = tokens
    account.account_users.find_by!(user: admin).destroy!
    expect(described_class.for_delivery(recipients, 'message.created', data, nil)).to eq([contact_token])
  end
end
