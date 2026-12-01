require 'rails_helper'

RSpec.describe 'Service Session Reports API', :service_sessions, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:default_timezone) { ActiveSupport::TimeZone[0]&.name }
  let(:start_of_today) { Time.current.in_time_zone(default_timezone).beginning_of_day.to_i }
  let(:end_of_today) { Time.current.in_time_zone(default_timezone).end_of_day.to_i }

  describe 'GET /api/v2/accounts/:account_id/service_session_reports/summary' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v2/accounts/#{account.id}/service_session_reports/summary"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:params) do
        {
          since: start_of_today.to_s,
          until: end_of_today.to_s,
          business_hours: true,
          inbox_id: '42'
        }
      end

      it 'returns unauthorized for agents' do
        get "/api/v2/accounts/#{account.id}/service_session_reports/summary",
            params: params,
            headers: agent.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'calls SummaryBuilder with symbolized params for admins' do
        summary_builder = instance_double(V2::Reports::ServiceSessions::SummaryBuilder)
        allow(V2::Reports::ServiceSessions::SummaryBuilder).to receive(:new).and_return(summary_builder)
        allow(summary_builder).to receive(:build).and_return(
          {
            open_sessions_count: 2,
            closed_sessions_count: 5,
            total_sessions: 5,
            avg_session_duration: 100.0,
            avg_first_response_time: 25.0,
            reopen_rate: 0.1,
            p95_first_response_time: 60,
            p95_session_resolution_time: 300,
            open_sessions_avg_age_seconds: 3600,
            open_sessions_p95_age_seconds: 7200,
            open_sessions_aging_buckets: { over_24h: 1, over_72h: 0, over_7d: 0 }
          }
        )

        get "/api/v2/accounts/#{account.id}/service_session_reports/summary",
            params: params,
            headers: admin.create_new_auth_token,
            as: :json

        expect(V2::Reports::ServiceSessions::SummaryBuilder).to have_received(:new).with(
          account: account,
          params: hash_including(
            since: start_of_today.to_s,
            until: end_of_today.to_s,
            business_hours: true,
            inbox_id: '42'
          )
        )
        expect(summary_builder).to have_received(:build)
        expect(response).to have_http_status(:success)
        expect(response.parsed_body['open_sessions_count']).to eq(2)
        expect(response.parsed_body['total_sessions']).to eq(5)
      end

      it 'returns unprocessable_entity when date range exceeds 6 months' do
        get "/api/v2/accounts/#{account.id}/service_session_reports/summary",
            params: { since: 1.year.ago.to_i.to_s, until: Time.current.to_i.to_s },
            headers: admin.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['error']).to eq(I18n.t('errors.reports.date_range_too_long'))
      end

      it 'returns unprocessable_entity when since is after until' do
        get "/api/v2/accounts/#{account.id}/service_session_reports/summary",
            params: { since: end_of_today.to_s, until: start_of_today.to_s },
            headers: admin.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['error']).to eq(I18n.t('errors.reports.invalid_date_range'))
      end
    end
  end

  describe 'GET /api/v2/accounts/:account_id/service_session_reports/open' do
    it 'returns pagination metadata for an administrator' do
      get "/api/v2/accounts/#{account.id}/service_session_reports/open",
          headers: admin.create_new_auth_token,
          as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body).to include(
        'sessions' => [],
        'page' => 1,
        'per_page' => 25,
        'total_count' => 0,
        'total_pages' => 0
      )
    end
  end

  describe 'filter validation' do
    [
      { since: 'invalid' }, { until: '1e10' }, { since: ['1'] },
      { since: '253402300800' }, { since: '-1' }, { until: { bad: '1' } },
      { inbox_id: '1junk' }, { team_id: '-1' }, { user_ids: '1,,2' },
      { label_ids: ['1'] }, { user_ids: '1,' }, { business_hours: 'maybe' },
      { page: '0' }, { page: '9223372036854775807' }, { per_page: '1.2' }
    ].each do |filters|
      it "rejects malformed filters #{filters}" do
        get "/api/v2/accounts/#{account.id}/service_session_reports/summary",
            params: filters, headers: admin.create_new_auth_token, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    it 'accepts one date boundary and clamps a valid large page size' do
      get "/api/v2/accounts/#{account.id}/service_session_reports/open",
          params: { since: start_of_today.to_s, per_page: '1000' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['per_page']).to eq(100)
    end
  end

  describe 'qualified service across endpoints' do
    let(:inbox) { create(:inbox, account: account) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, status: :resolved) }
    let(:event) do
      create(:reporting_event, account: account, inbox: inbox, conversation: conversation, user: agent,
                               name: 'conversation_resolved', event_start_time: 2.hours.ago, event_end_time: 1.hour.ago)
    end

    it 'uses the same minimum for the summary, closed list and group counts' do
      insert_support_messages(event, count: 2)
      headers = admin.create_new_auth_token
      get "/api/v2/accounts/#{account.id}/service_session_reports/summary", headers: headers
      expect(response.parsed_body['total_sessions']).to eq(0)
      insert_support_messages(event, count: 1)
      get "/api/v2/accounts/#{account.id}/service_session_reports/summary", headers: headers
      expect(response.parsed_body['total_sessions']).to eq(1)
      get "/api/v2/accounts/#{account.id}/service_session_reports/closed", headers: headers
      expect(response.parsed_body['total_count']).to eq(1)
      get "/api/v2/accounts/#{account.id}/service_session_reports/by_inbox", headers: headers
      expect(response.parsed_body.sole['closed_sessions_count']).to eq(1)
    end

    it 'allows an agent with report_manage and rejects cross-account requests' do
      role = create(:custom_role, account: account, permissions: ['report_manage'])
      agent.account_users.find_by!(account: account).update!(custom_role: role)
      headers = agent.create_new_auth_token
      get "/api/v2/accounts/#{account.id}/service_session_reports/summary", headers: headers
      expect(response).to have_http_status(:ok)
      other_account = create(:account)
      get "/api/v2/accounts/#{other_account.id}/service_session_reports/summary", headers: headers
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
