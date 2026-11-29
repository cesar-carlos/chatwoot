/* global axios */
import ApiClient from './ApiClient';

class ServiceSessionReportsAPI extends ApiClient {
  constructor() {
    super('service_session_reports', { accountScoped: true, apiVersion: 'v2' });
  }

  summary(params = {}, options = {}) {
    return this.fetchData('summary', params, options);
  }

  open(params = {}, options = {}) {
    return this.fetchData('open', params, options);
  }

  closed(params = {}, options = {}) {
    return this.fetchData('closed', params, options);
  }

  byAgent(params = {}, options = {}) {
    return this.fetchData('by_agent', params, options);
  }

  byInbox(params = {}, options = {}) {
    return this.fetchData('by_inbox', params, options);
  }

  byTeam(params = {}, options = {}) {
    return this.fetchData('by_team', params, options);
  }

  byLabel(params = {}, options = {}) {
    return this.fetchData('by_label', params, options);
  }

  fetchData(
    path,
    {
      since,
      until,
      businessHours,
      inboxId,
      teamId,
      userIds,
      labelIds,
      page,
      perPage,
    } = {},
    { signal } = {}
  ) {
    return axios.get(`${this.url}/${path}`, {
      signal,
      params: {
        since,
        until,
        business_hours: businessHours,
        inbox_id: inboxId,
        team_id: teamId,
        user_ids: userIds,
        label_ids: labelIds,
        page,
        per_page: perPage,
      },
    });
  }
}

export default new ServiceSessionReportsAPI();
