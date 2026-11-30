import API from 'dashboard/api/serviceSessionReports';

describe('service session API', () => {
  const originalAxios = window.axios;
  beforeEach(() => {
    window.axios = { get: vi.fn().mockResolvedValue({ data: {} }) };
  });
  afterEach(() => {
    window.axios = originalAxios;
  });

  it.each([
    ['summary', 'summary'],
    ['open', 'open'],
    ['closed', 'closed'],
    ['byAgent', 'by_agent'],
    ['byInbox', 'by_inbox'],
    ['byTeam', 'by_team'],
    ['byLabel', 'by_label'],
  ])('forwards filters and cancellation for %s', async (method, path) => {
    const { signal } = new AbortController();
    await API[method](
      { since: 1, until: 2, userIds: '3', labelIds: '4', businessHours: true },
      { signal }
    );
    expect(window.axios.get).toHaveBeenCalledWith(
      expect.stringContaining(`service_session_reports/${path}`),
      expect.objectContaining({
        signal,
        params: expect.objectContaining({
          since: 1,
          until: 2,
          user_ids: '3',
          label_ids: '4',
          business_hours: true,
        }),
      })
    );
  });
});
