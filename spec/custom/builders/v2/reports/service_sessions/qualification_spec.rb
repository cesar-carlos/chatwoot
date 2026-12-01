require 'rails_helper'

RSpec.describe V2::Reports::ServiceSessions::Qualification, :service_sessions do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, lock_to_single_conversation: false) }
  let(:user) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: user, status: :resolved) }
  let(:start_time) { 3.days.ago.change(usec: 0) }
  let(:end_time) { 1.day.ago.change(usec: 0) }
  let!(:event) do
    create(:reporting_event, account: account, inbox: inbox, user: user, conversation: conversation,
                             name: 'conversation_resolved', event_start_time: start_time, event_end_time: end_time,
                             value: 120, value_in_business_hours: 60)
  end
  let(:params) { { since: (end_time - 1.hour).to_i, until: (end_time + 1.hour).to_i } }

  def report(filters = params)
    V2::Reports::ServiceSessions::SummaryBuilder.new(account: account, params: filters).build
  end

  [0, 2, 3, 4].each do |count|
    it "requires three agent messages (#{count} messages)" do
      insert_support_messages(event, count: count)
      expected = count >= 3 ? 1 : 0
      expect(report).to include(closed_sessions_count: expected, total_sessions: expected)
    end
  end

  it 'does not count customer messages toward the cycle minimum' do
    insert_contact_messages(event, count: 5)
    insert_support_messages(event, count: 2)
    expect(report[:total_sessions]).to eq(0)
  end

  it 'counts an agent voice note without text as a cycle interaction' do
    insert_support_messages(event, count: 2)
    insert_agent_audio_messages(event)
    expect(report[:total_sessions]).to eq(1)
  end

  it 'counts a WhatsApp phone echo without a User sender as an agent interaction' do
    insert_support_messages(event, count: 2)
    insert_phone_echo_messages(event)
    expect(report[:total_sessions]).to eq(1)
  end

  it 'does not count an automated welcome toward the cycle minimum' do
    insert_support_messages(event, count: 2)
    insert_support_messages(event, count: 1, content_attributes: { automation_rule_id: 7 })
    expect(report[:total_sessions]).to eq(0)
  end

  [
    { private: true }, { message_type: 0 }, { message_type: 2 }, { message_type: 3 },
    { sender_type: 'AgentBot' }, { sender_type: nil, sender_id: nil }, { status: 3 },
    { content_attributes: { automation_rule_id: 7 } },
    { content_attributes: { conversation_workflow_rule_id: 7 } },
    { content_attributes: { forwarded_message_id: 7 } },
    { content_attributes: { deleted: true } }, { additional_attributes: { campaign_id: 7 } }
  ].each do |attributes|
    it "excludes nonqualifying messages: #{attributes}" do
      insert_support_messages(event, count: 2)
      insert_support_messages(event, count: 3, **attributes)
      expect(report[:total_sessions]).to eq(0)
    end
  end

  it 'keeps open backlog visible without counting it as completed service' do
    conversation.update!(status: :open)
    result = report({})
    expect(result).to include(open_sessions_count: 1, closed_sessions_count: 0, total_sessions: 0)
    expect(result[:open_sessions_avg_age_seconds]).not_to be_nil
  end

  it 'does not count messages before the start or after resolution' do
    insert_support_messages(event, count: 2)
    insert_support_messages(event, count: 3, created_at: start_time - 1.second)
    insert_support_messages(event, count: 3, created_at: end_time + 1.second)
    expect(report[:total_sessions]).to eq(0)
  end

  [false, true].each do |locked|
    it "does not reuse messages from a previous cycle with lock #{locked}" do
      inbox.update!(lock_to_single_conversation: locked)
      previous_end = start_time + 1.hour
      previous = create(:reporting_event, account: account, inbox: inbox, user: user, conversation: conversation,
                                          name: 'conversation_resolved', event_start_time: start_time, event_end_time: previous_end)
      insert_support_messages(previous)
      insert_support_messages(event, count: 2, created_at: previous_end + 1.hour)
      expect(report[:total_sessions]).to eq(0)
      insert_support_messages(event, count: 1, created_at: previous_end + 2.hours)
      expect(report).to include(total_sessions: 1, reopen_rate: 1.0)
    end
  end

  it 'does not reuse messages for duplicate resolutions at the same instant' do
    insert_support_messages(event)
    event.dup.save!
    expect(report[:total_sessions]).to eq(1)
  end

  it 'uses first response from qualified closing cycles even outside the closing date filter' do
    insert_support_messages(event)
    create(:reporting_event, account: account, inbox: inbox, user: user, conversation: conversation,
                             name: 'first_response', event_start_time: start_time, event_end_time: start_time + 5.minutes,
                             value: 300, value_in_business_hours: 100)
    expect(report).to include(avg_first_response_time: 300.0, p95_first_response_time: 300)
    expect(report(params.merge(business_hours: true))).to include(avg_first_response_time: 100.0, avg_session_duration: 60.0)
  end

  it 'keeps historical assignee and inbox in the closed list' do
    insert_support_messages(event)
    conversation.update!(assignee: create(:user, account: account))
    result = V2::Reports::ServiceSessions::ClosedSessionsBuilder.new(account: account, params: params).build
    expect(result[:sessions].sole[:assignee][:id]).to eq(user.id)
    expect(result[:sessions].sole[:inbox][:id]).to eq(inbox.id)
  end

  it 'keeps totals and averages consistent with multiple matching labels' do
    insert_support_messages(event)
    3.times { |index| ActsAsTaggableOn::Tag.create!(name: "unrelated-#{index}") }
    %w[one two].each { |title| create(:label, account: account, title: title) }
    conversation.update!(label_list: 'one, two')
    labels = account.labels.where(title: %w[one two])
    result = report(params.merge(label_ids: labels.pluck(:id).join(',')))
    expect(result).to include(total_sessions: 1, avg_session_duration: 120.0)
    expect(report(params.merge(label_ids: labels.first.id.to_s))[:total_sessions]).to eq(1)
    rows = V2::Reports::ServiceSessions::LabelBuilder.new(account: account, params: {}).build
    expect(rows.map { |row| row[:closed_sessions_count] }).to eq([1, 1])
    inbox_rows = V2::Reports::ServiceSessions::InboxBuilder.new(account: account, params: {}).build
    expect(inbox_rows.sole[:closed_sessions_count]).to eq(1)
    filtered_inbox_ids = V2::Reports::ServiceSessions::InboxBuilder.new(
      account: account, params: params.merge(inbox_id: inbox.id.to_s)
    ).build.map { |row| row[:id] }
    expect(filtered_inbox_ids).to eq([inbox.id])
  end

  it 'does not treat a different account label id as a local tag id' do
    insert_support_messages(event)
    conversation.update!(label_list: 'shared')
    foreign_label = create(:label, title: 'shared')
    expect(report(params.merge(label_ids: foreign_label.id.to_s))[:total_sessions]).to eq(0)
  end

  it 'includes sent, delivered and read messages from different human agents' do
    insert_support_messages(event, count: 1, status: Message.statuses.fetch('delivered'))
    insert_support_messages(event, count: 1, status: Message.statuses.fetch('read'))
    insert_support_messages(event, count: 1, sender_id: create(:user, account: account).id)
    expect(report[:total_sessions]).to eq(1)
  end

  it 'keeps the historical human author when the closed cycle is unassigned' do
    insert_support_messages(event)
    event.update!(user: nil)
    expect(report[:total_sessions]).to eq(1)
    sessions = V2::Reports::ServiceSessions::ClosedSessionsBuilder.new(account: account, params: params).build[:sessions]
    expect(sessions.sole[:assignee]).to be_nil
  end

  it 'does not use a first response from a previous cycle' do
    previous = create(:reporting_event, account: account, inbox: inbox, user: user, conversation: conversation,
                                        name: 'conversation_resolved', event_start_time: start_time,
                                        event_end_time: start_time + 1.hour)
    create(:reporting_event, account: account, inbox: inbox, user: user, conversation: conversation,
                             name: 'first_response', event_start_time: start_time,
                             event_end_time: previous.event_end_time - 1.minute, value: 60)
    insert_support_messages(event)
    expect(report).to include(total_sessions: 1, avg_first_response_time: nil, p95_first_response_time: nil)
  end

  it 'uses stable pagination when resolutions have equal timestamps' do
    insert_support_messages(event)
    other_conversation = create(:conversation, account: account, inbox: inbox, status: :resolved)
    second = create(:reporting_event, account: account, inbox: inbox, user: user, conversation: other_conversation,
                                      name: 'conversation_resolved', event_start_time: start_time, event_end_time: end_time)
    insert_support_messages(second)
    first_page = V2::Reports::ServiceSessions::ClosedSessionsBuilder.new(account: account, params: { per_page: 1 }).build
    second_page = V2::Reports::ServiceSessions::ClosedSessionsBuilder.new(account: account, params: { per_page: 1, page: 2 }).build
    expect(first_page[:sessions].sole[:id]).to eq(second.id)
    expect(second_page[:sessions].sole[:id]).to eq(event.id)
    expect(first_page[:total_count]).to eq(2)
  end

  it 'does not expose another account or qualify a cycle with its messages' do
    other = create(:account)
    insert_support_messages(event, account_id: other.id)
    expect(report[:total_sessions]).to eq(0)
    expect(V2::Reports::ServiceSessions::SummaryBuilder.new(account: other, params: {}).build[:total_sessions]).to eq(0)
  end
end
