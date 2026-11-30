import { effectScope } from 'vue';
import { useServiceSessionReports } from 'customDashboard/composables/useServiceSessionReports';
import API from 'dashboard/api/serviceSessionReports';

vi.mock('dashboard/api/serviceSessionReports', () => ({
  default: {
    summary: vi.fn(),
    open: vi.fn(),
    closed: vi.fn(),
    byAgent: vi.fn(),
  },
}));

const deferred = () => {
  let resolve;
  let reject;
  const promise = new Promise((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
};

describe('service session report requests', () => {
  let scope;
  let reports;
  let onError;
  beforeEach(() => {
    scope = effectScope();
    onError = vi.fn();
    reports = scope.run(() => useServiceSessionReports(onError));
  });
  afterEach(() => scope.stop());

  it('ignores an old response even when transport ignores cancellation', async () => {
    const old = deferred();
    const current = deferred();
    API.summary
      .mockReturnValueOnce(old.promise)
      .mockReturnValueOnce(current.promise);
    const first = reports.fetchReport('summary', { since: 1 });
    const second = reports.fetchReport('summary', { since: 2 });
    old.resolve({ data: { total_sessions: 99 } });
    await first;
    expect(reports.summary.value).toBeNull();
    expect(reports.isLoading.value).toBe(true);
    current.resolve({ data: { total_sessions: 5 } });
    await second;
    expect(reports.summary.value.total_sessions).toBe(5);
    expect(reports.isLoading.value).toBe(false);
  });

  it('clears results on filter changes and suppresses errors from old requests', async () => {
    const old = deferred();
    API.open.mockReturnValue(old.promise);
    const first = reports.fetchReport('open', {});
    reports.reset();
    old.reject(new Error('old error'));
    await first;
    expect(reports.tabData.value).toEqual({});
    expect(onError).not.toHaveBeenCalled();
  });

  it('cancels a pending request when switching to a cached tab', async () => {
    API.byAgent.mockResolvedValue({ data: [{ id: 1 }] });
    await reports.fetchReport('byAgent', {});
    const old = deferred();
    API.open.mockReturnValue(old.promise);
    const first = reports.fetchReport('open', {});
    await reports.fetchReport('byAgent', {});
    expect(API.byAgent).toHaveBeenCalledTimes(1);
    expect(reports.isLoading.value).toBe(false);
    old.resolve({ data: { sessions: ['stale'] } });
    await first;
    expect(reports.tabData.value.open).toBeUndefined();
  });

  it('clears an old page before refetch and shows failures', async () => {
    API.closed.mockResolvedValueOnce({ data: { sessions: ['first page'] } });
    await reports.fetchReport('closed', { page: 1 });
    API.closed.mockRejectedValueOnce(new Error('failed'));
    await reports.fetchReport('closed', { page: 2 }, true);
    expect(reports.tabData.value.closed).toBeUndefined();
    expect(onError).toHaveBeenCalledOnce();
    expect(reports.isLoading.value).toBe(false);
  });

  it('ignores responses after unmount', async () => {
    const old = deferred();
    API.summary.mockReturnValue(old.promise);
    const pending = reports.fetchReport('summary', {});
    scope.stop();
    old.resolve({ data: { total_sessions: 99 } });
    await pending;
    expect(reports.summary.value).toBeNull();
  });
});
