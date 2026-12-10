import { mount } from '@vue/test-utils';
import { defineComponent } from 'vue';
import API from 'customDashboard/api/contactLabelOperations';
import { useContactLabelMaintenance } from '../useContactLabelMaintenance';

vi.mock('customDashboard/api/contactLabelOperations', () => ({
  default: {
    create: vi.fn(),
    show: vi.fn(),
    list: vi.fn(),
    confirm: vi.fn(),
    resume: vi.fn(),
  },
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
const result = (status, extras = {}) => ({
  data: { id: 9, status, ...extras },
});

describe('contact label maintenance requests', () => {
  let manager;
  let wrapper;
  let finished;
  beforeEach(() => {
    vi.useFakeTimers();
    finished = vi.fn();
    wrapper = mount(
      defineComponent({
        setup() {
          manager = useContactLabelMaintenance(2, finished);
          return () => null;
        },
      })
    );
  });
  afterEach(() => {
    wrapper.unmount();
    vi.useRealTimers();
    vi.clearAllMocks();
  });

  it('waits for completion instead of treating enqueue as success', async () => {
    API.create.mockResolvedValue(result('preparing'));
    API.show
      .mockResolvedValueOnce(result('ready'))
      .mockResolvedValueOnce(result('completed'));
    API.confirm.mockResolvedValue(result('queued'));
    await manager.prepare({ operation: 'add' });
    expect(finished).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(2000);
    expect(manager.operation.value.status).toBe('ready');
    await manager.confirm();
    expect(finished).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(2000);
    expect(finished).toHaveBeenCalledTimes(1);
    expect(API.confirm).toHaveBeenCalledWith(2, 9);
  });

  it('ignores an invalidated review response', async () => {
    let resolve;
    API.create.mockReturnValue(
      new Promise(done => {
        resolve = done;
      })
    );
    const pending = manager.prepare({});
    manager.invalidate();
    resolve(result('ready'));
    await pending;
    expect(manager.operation.value).toBeNull();
  });

  it('shows errors and supports explicit recovery', async () => {
    API.create
      .mockRejectedValueOnce(new Error('offline'))
      .mockResolvedValue(result('ready'));
    await manager.prepare({});
    expect(manager.error.value).toBe('LABEL_MAINTENANCE.REQUEST_ERROR');
    await manager.prepare({});
    expect(manager.error.value).toBe('');
    expect(manager.operation.value.status).toBe('ready');
  });

  it('blocks duplicate clicks and stops polling on unmount', async () => {
    let resolve;
    API.create.mockReturnValue(
      new Promise(done => {
        resolve = done;
      })
    );
    const pending = manager.prepare({});
    await manager.prepare({});
    expect(API.create).toHaveBeenCalledTimes(1);
    resolve(result('processing'));
    await pending;
    wrapper.unmount();
    await vi.advanceTimersByTimeAsync(4000);
    expect(API.show).not.toHaveBeenCalled();
  });

  it('loads history and resumes with the captured account', async () => {
    API.list.mockResolvedValue({ data: [{ id: 9 }] });
    API.show.mockResolvedValue(result('processing', { stalled: true }));
    API.resume.mockResolvedValue(result('processing', { stalled: false }));
    await manager.loadHistory();
    expect(manager.history.value).toEqual([{ id: 9 }]);
    await manager.select(9);
    await manager.resume();
    expect(API.resume).toHaveBeenCalledWith(2, 9);
  });
  it('clears a history failure after a successful refresh', async () => {
    API.list.mockRejectedValueOnce(new Error('offline'));
    await manager.loadHistory();
    expect(manager.error.value).toBe('LABEL_MAINTENANCE.REQUEST_ERROR');
    API.list.mockResolvedValue({ data: [] });
    await manager.loadHistory();
    expect(manager.error.value).toBe('');
  });

  it('does not let a history error interrupt operation polling', async () => {
    let resolve;
    API.create.mockReturnValue(
      new Promise(done => {
        resolve = done;
      })
    );
    API.list.mockRejectedValue(new Error('offline'));
    API.show.mockResolvedValue(result('ready'));
    const pending = manager.prepare({});
    await manager.loadHistory();
    resolve(result('preparing'));
    await pending;
    await vi.advanceTimersByTimeAsync(2000);
    expect(API.show).toHaveBeenCalledWith(2, 9);
    expect(manager.operation.value.status).toBe('ready');
  });

  it('ignores history responses superseded by a newer refresh', async () => {
    let resolve;
    API.list.mockReturnValueOnce(
      new Promise(done => {
        resolve = done;
      })
    );
    const first = manager.loadHistory();
    API.list.mockResolvedValueOnce({ data: [{ id: 10 }] });
    await manager.loadHistory();
    resolve({ data: [{ id: 9 }] });
    await first;
    expect(manager.history.value).toEqual([{ id: 10 }]);
  });
  it('keeps the history response when form changes invalidate only the review', async () => {
    let resolve;
    API.list.mockReturnValueOnce(
      new Promise(done => {
        resolve = done;
      })
    );
    const pending = manager.loadHistory();
    expect(manager.historyLoading.value).toBe(true);
    manager.invalidate();
    expect(manager.historyLoading.value).toBe(true);
    resolve({ data: [{ id: 12 }] });
    await pending;
    expect(manager.history.value).toEqual([{ id: 12 }]);
    expect(manager.historyLoading.value).toBe(false);
  });

  it('keeps the latest history request loading when an earlier request finishes', async () => {
    let firstResolve;
    let lastReject;
    API.list.mockReturnValueOnce(
      new Promise(done => {
        firstResolve = done;
      })
    );
    API.list.mockReturnValueOnce(
      new Promise((_done, reject) => {
        lastReject = reject;
      })
    );
    const first = manager.loadHistory();
    const last = manager.loadHistory();
    firstResolve({ data: [] });
    await first;
    expect(manager.historyLoading.value).toBe(true);
    lastReject(new Error('offline'));
    await last;
    expect(manager.historyLoading.value).toBe(false);
    manager.invalidate();
    expect(manager.error.value).toBe('LABEL_MAINTENANCE.REQUEST_ERROR');
  });
});
