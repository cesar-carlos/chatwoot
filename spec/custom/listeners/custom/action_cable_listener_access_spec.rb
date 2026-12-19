require 'rails_helper'

RSpec.describe ActionCableListener do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account) }
  let(:permissions) { %w[conversation_participating_manage] }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: other) }
  let(:token) { agent.pubsub_token }
  let(:revocation) { { account_id: account.id, id: conversation.display_id } }

  before do
    [agent, other].each { |user| create(:inbox_member, inbox: inbox, user: user) }
    account.account_users.find_by!(user: agent).update!(custom_role: create(:custom_role, account: account, permissions: permissions))
    conversation
    clear_enqueued_jobs
    allow(ActionCable.server).to receive(:broadcast)
  end

  def deliver
    perform_enqueued_jobs(only: ActionCableBroadcastJob)
  end

  def expect_revocation_only
    deliver
    expect(ActionCable.server).to have_received(:broadcast).with(token, anything).once
    expect(ActionCable.server).to have_received(:broadcast).with(token, { event: 'conversation.access_revoked', data: revocation })
  end

  it 'sends only identifiers on transfer even if a full conversation and a note were already queued' do
    conversation.update!(assignee: agent)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: other, private: true, message_type: :outgoing)
    conversation.update!(assignee: other)

    expect_revocation_only
    expect(ActionCable.server).to have_received(:broadcast).with(other.pubsub_token, hash_including(event: 'assignee.changed')).at_least(:once)
  end

  it 'does not remove a conversation if access returns before delivery' do
    conversation.update!(assignee: agent)
    conversation.update!(assignee: other)
    conversation.update!(assignee: agent)
    deliver

    expect(ActionCable.server).not_to have_received(:broadcast).with(token, hash_including(event: 'conversation.access_revoked'))
    expect(ActionCable.server).to have_received(:broadcast).with(token, hash_including(event: 'assignee.changed')).at_least(:once)
  end

  it 'keeps a participant informed after reassignment' do
    create(:conversation_participant, conversation: conversation, user: agent)
    conversation.update!(assignee: agent)
    clear_enqueued_jobs
    conversation.update!(assignee: other)
    deliver

    expect(ActionCable.server).not_to have_received(:broadcast).with(token, hash_including(event: 'conversation.access_revoked'))
    expect(ActionCable.server).to have_received(:broadcast).with(token, hash_including(event: 'assignee.changed')).once
  end

  context 'with unassigned access' do
    let(:permissions) { %w[conversation_unassigned_manage] }

    it 'does not disclose a new conversation that was never visible to the agent' do
      create(:conversation, account: account, inbox: inbox, assignee: other)
      deliver
      expect(ActionCable.server).not_to have_received(:broadcast).with(token, hash_including(event: 'conversation.access_revoked'))
    end

    it 'only invalidates the previous view when a bot takes the conversation' do
      conversation.update!(assignee: nil)
      clear_enqueued_jobs
      conversation.update!(ai_assignee: create(:agent_bot, account: account))
      expect_revocation_only
    end
  end

  context 'with team access' do
    let(:permissions) { %w[conversation_team_unassigned_manage] }

    before do
      create(:team_member, team: team, user: agent)
      conversation.update!(team: team, assignee: nil)
      clear_enqueued_jobs
    end

    it 'delivers messages for the team and assignment events for the new owner' do
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming)
      deliver
      expect(ActionCable.server).to have_received(:broadcast).with(token, hash_including(event: 'message.created')).once
      conversation.update!(assignee: agent)
      deliver
      expect(ActionCable.server).to have_received(:broadcast).with(token, hash_including(event: 'assignee.changed')).once
    end

    it 'removes the previous team without disclosing the destination' do
      destination = create(:team, account: account)
      clear_enqueued_jobs
      conversation.update!(team: destination)
      expect_revocation_only
    end
  end

  it 'withholds queued private notes after a regular inbox member is removed' do
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: agent, private: true, message_type: :outgoing)
    inbox.inbox_members.find_by!(user: other).destroy!
    deliver
    expect(ActionCable.server).not_to have_received(:broadcast).with(other.pubsub_token, hash_including(event: 'message.created'))
  end

  it 'does not grant access through a mention without the participating permission' do
    account.account_users.find_by!(user: agent).update!(custom_role: create(:custom_role, account: account, permissions: ['contact_manage']))
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: other, private: true,
                     message_type: :outgoing, content: "Hi [@Agent](mention://user/#{agent.id}/Agent)")
    deliver
    expect(ActionCable.server).not_to have_received(:broadcast).with(token, hash_including(event: 'message.created'))
  end

  it 'persists participation before sending a private team mention and excludes outsiders' do
    outsider = create(:user, account: account, role: :agent)
    [agent, outsider].each { |user| create(:team_member, team: team, user: user) }
    clear_enqueued_jobs
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: other, private: true,
                     message_type: :outgoing, content: "Hi [@Team](mention://team/#{team.id}/Team)")
    expect(conversation.conversation_participants.exists?(user: agent)).to be(true)
    expect(conversation.conversation_participants.exists?(user: outsider)).to be(false)
    deliver
    expect(ActionCable.server).to have_received(:broadcast).with(token, hash_including(event: 'message.created')).once
    expect(ActionCable.server).not_to have_received(:broadcast).with(outsider.pubsub_token, anything)
  end
end
