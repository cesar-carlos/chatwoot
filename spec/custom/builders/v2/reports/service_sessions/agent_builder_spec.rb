require 'rails_helper'

RSpec.describe V2::Reports::ServiceSessions::AgentBuilder, :service_sessions do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent_a) { create(:user, account: account, role: :agent) }
  let(:agent_b) { create(:user, account: account, role: :agent) }
  let(:params) do
    {
      since: 1.week.ago.beginning_of_day.to_i,
      until: Time.current.end_of_day.to_i
    }
  end
  let(:builder) { described_class.new(account: account, params: params) }

  before do
    create(
      :conversation,
      account: account,
      inbox: inbox,
      assignee: agent_a,
      status: :open,
      created_at: 1.day.ago
    )
    resolved = create(
      :conversation,
      account: account,
      inbox: inbox,
      assignee: agent_a,
      status: :resolved,
      created_at: 2.days.ago
    )
    create(
      :reporting_event,
      account: account,
      inbox: inbox,
      conversation: resolved,
      user: agent_b,
      name: 'conversation_resolved',
      value: 80,
      event_start_time: 2.days.ago,
      event_end_time: 1.day.ago
    )
    account.reporting_events.where(name: 'conversation_resolved').each { |event| insert_support_messages(event) }
  end

  describe '#build' do
    it 'counts open sessions by current assignee and closed sessions by the event user' do
      rows = builder.build.index_by { |row| row[:id] }

      expect(rows[agent_a.id]).to include(open_sessions_count: 1, closed_sessions_count: 0)
      expect(rows[agent_b.id]).to include(open_sessions_count: 0, closed_sessions_count: 1, avg_session_duration: 80.0)
    end

    it 'keeps historical counts after an agent leaves the account' do
      agent_b.account_users.find_by!(account: account).destroy!
      rows = builder.build.index_by { |row| row[:id] }
      expect(rows[agent_b.id]).to include(closed_sessions_count: 1, name: agent_b.name)
    end

    it 'includes an unassigned row only when there are unassigned sessions' do
      event = account.reporting_events.find_by!(name: 'conversation_resolved')
      event.update!(user: nil)
      rows = builder.build.index_by { |row| row[:id] }
      expect(rows[0]).to include(name: nil, closed_sessions_count: 1, avg_session_duration: 80.0)
      expect(rows.values.sum { |row| row[:closed_sessions_count] }).to eq(1)
    end

    it 'does not add an empty unassigned row' do
      expect(builder.build.map { |row| row[:id] }).not_to include(0)
    end

    it 'lists only the filtered agent' do
      rows = described_class.new(account: account, params: params.merge(user_ids: agent_b.id.to_s)).build

      expect(rows.map { |row| row[:id] }).to eq([agent_b.id])
      expect(rows.sole).to include(closed_sessions_count: 1, open_sessions_count: 0)
    end

    it 'sorts agents with completed services first' do
      expect(builder.build.map { |row| row[:id] }).to eq([agent_b.id, agent_a.id])
    end
  end
end
