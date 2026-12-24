import { mount, flushPromises } from '@vue/test-utils';
import { h, inject, nextTick, reactive, ref } from 'vue';
import { providePwaUpdates } from 'customDashboard/composables/usePwaUpdates';
import {
  PWA_UPDATES,
  usePwaUpdateGuard,
} from 'customDashboard/composables/usePwaUpdateGuard';
import { isPwaStandalone } from 'customDashboard/helper/pushHelper';
import { useCallsStore } from 'dashboard/stores/calls';
import { isCallJoining } from 'dashboard/composables/useCallSession';
import {
  isOutboundInitiationActive,
  getActiveInboxId,
} from 'customDashboard/composables/wavoip/useWavoipActiveCall';

vi.mock('dashboard/stores/calls', () => ({ useCallsStore: vi.fn() }));
vi.mock('dashboard/composables/useCallSession', () => ({
  isCallJoining: vi.fn(),
}));
vi.mock('customDashboard/composables/wavoip/useWavoipActiveCall', () => ({
  getActiveInboxId: vi.fn(),
  isOutboundInitiationActive: vi.fn(),
}));
vi.mock('customDashboard/helper/pushHelper', () => ({
  isPwaStandalone: vi.fn(),
}));

const response = version => ({ ok: true, json: async () => ({ version }) });
const request = vi.fn();
const reload = vi.fn();
const user = ref(1);
const composing = ref(false);
const calls = reactive({ hasActiveCall: false, hasIncomingCall: false });
const version = '91.0.0';
let wrapper;
let update;
let visibility;

function render() {
  const Editor = {
    setup() {
      update = inject(PWA_UPDATES, null);
      usePwaUpdateGuard(() => composing.value);
      return () => null;
    },
  };
  wrapper = mount({
    setup() {
      providePwaUpdates(() => user.value, reload);
      return () => h(Editor);
    },
  });
  return flushPromises();
}

beforeEach(() => {
  vi.useFakeTimers({
    toFake: [
      'setInterval',
      'clearInterval',
      'setTimeout',
      'clearTimeout',
      'Date',
    ],
  });
  visibility = 'visible';
  vi.spyOn(document, 'visibilityState', 'get').mockImplementation(
    () => visibility
  );
  vi.stubGlobal('fetch', request);
  request.mockResolvedValue(response(version));
  user.value = 1;
  composing.value = false;
  calls.hasActiveCall = false;
  calls.hasIncomingCall = false;
  isPwaStandalone.mockReturnValue(true);
  useCallsStore.mockReturnValue(calls);
});

afterEach(() => {
  wrapper.unmount();
  sessionStorage.clear();
  vi.useRealTimers();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe('installed dashboard updates', () => {
  it('leaves regular browser sessions alone', async () => {
    isPwaStandalone.mockReturnValue(false);
    await render();
    expect(update).toBeNull();
    expect(request).not.toHaveBeenCalled();
  });

  it('uses the loaded version even if the server build changed', async () => {
    await render();
    expect(update.newer).toBe(true);
    expect(request).toHaveBeenCalledWith(
      '/pwa-version',
      expect.objectContaining({ cache: 'no-store', credentials: 'omit' })
    );
    request.mockResolvedValueOnce(response(update.current));
    await update.check();
    expect(update.newer).toBe(false);
    expect(reload).not.toHaveBeenCalled();
  });

  it.each(['0.1.0', '91.2.0-beta.1', 'v99.0.0', 32, ''])(
    'ignores older or invalid server versions (%s)',
    async candidate => {
      request.mockResolvedValueOnce(response(candidate));
      await render();
      expect(update.newer).toBe(false);
      expect(reload).not.toHaveBeenCalled();
    }
  );

  it('checks every fifteen minutes while visible, resumes and cleans up', async () => {
    await render();
    const interval = 15 * 60 * 1000;
    await vi.advanceTimersByTimeAsync(interval);
    expect(request).toHaveBeenCalledTimes(2);
    visibility = 'hidden';
    document.dispatchEvent(new Event('visibilitychange'));
    await vi.advanceTimersByTimeAsync(interval);
    expect(request).toHaveBeenCalledTimes(2);
    visibility = 'visible';
    document.dispatchEvent(new Event('visibilitychange'));
    await flushPromises();
    expect(request).toHaveBeenCalledTimes(3);
    wrapper.unmount();
    window.dispatchEvent(new Event('online'));
    await vi.advanceTimersByTimeAsync(interval);
    expect(request).toHaveBeenCalledTimes(3);
  });

  it('limits reminders by user, release and time', async () => {
    await render();
    update.postpone();
    expect(update.postponed).toBe(true);
    await vi.advanceTimersByTimeAsync(4 * 60 * 60 * 1000);
    expect(update.postponed).toBe(false);
    update.postpone();
    request.mockResolvedValueOnce(response('91.0.1'));
    await update.check();
    expect(update.postponed).toBe(false);
    user.value = 2;
    await flushPromises();
    expect(update.available).toBe(version);
    expect(update.postponed).toBe(false);
  });

  it('rechecks before a single explicit reload and suppresses repeat prompts', async () => {
    await render();
    expect(reload).not.toHaveBeenCalled();
    await Promise.all([update.apply(), update.apply()]);
    expect(request).toHaveBeenCalledTimes(2);
    expect(reload).toHaveBeenCalledTimes(1);
    wrapper.unmount();
    await render();
    expect(update.postponed).toBe(true);
  });

  it('does not reload after a rollback, a different release, or a network failure', async () => {
    await render();
    request.mockResolvedValueOnce(response('0.0.1'));
    await update.apply();
    expect(update.newer).toBe(false);
    await update.check();
    request.mockResolvedValueOnce(response('92.0.1'));
    await update.apply();
    request.mockRejectedValueOnce(new TypeError('offline'));
    await update.apply();
    expect(reload).not.toHaveBeenCalled();
    expect(update.failed).toBe(true);
    window.dispatchEvent(new Event('online'));
    await flushPromises();
    expect(update.failed).toBe(false);
    expect(update.newer).toBe(true);
  });

  it('keeps a draft in place until the editor is clear', async () => {
    await render();
    composing.value = true;
    expect(update.blocked).toBe(true);
    await update.apply();
    expect(reload).not.toHaveBeenCalled();
    composing.value = false;
    expect(update.blocked).toBe(false);
  });

  it.each(['hasIncomingCall', 'hasActiveCall'])(
    'protects calls (%s)',
    async flag => {
      await render();
      calls[flag] = true;
      await update.apply();
      expect(reload).not.toHaveBeenCalled();
      expect(request).toHaveBeenCalledTimes(1);
    }
  );

  it.each([
    ['joining', isCallJoining],
    ['dialing', isOutboundInitiationActive],
    ['using Wavoip', getActiveInboxId],
  ])('protects calls while %s', async (_, check) => {
    await render();
    check.mockReturnValue(true);
    await update.apply();
    expect(reload).not.toHaveBeenCalled();
    expect(request).toHaveBeenCalledTimes(1);
  });

  it('does not interrupt work begun while rechecking', async () => {
    await render();
    const attempt = update.apply();
    composing.value = true;
    await attempt;
    expect(reload).not.toHaveBeenCalled();
    expect(update.postponed).toBe(false);
  });

  it('does not reload a suspended app and checks again on return', async () => {
    await render();
    const attempt = update.apply();
    visibility = 'hidden';
    document.dispatchEvent(new Event('visibilitychange'));
    await attempt;
    expect(reload).not.toHaveBeenCalled();
    visibility = 'visible';
    document.dispatchEvent(new Event('visibilitychange'));
    await flushPromises();
    expect(request).toHaveBeenCalledTimes(3);
  });

  it('times out a stalled check and allows a fresh manual check', async () => {
    request.mockImplementationOnce(
      (_, { signal }) =>
        new Promise((resolve, reject) => {
          signal.addEventListener('abort', () => reject(signal.reason));
        })
    );
    await render();
    expect(update.checking).toBe(true);
    await vi.advanceTimersByTimeAsync(10000);
    expect(update.checking).toBe(false);
    expect(update.failed).toBe(true);
    await update.check();
    expect(update.newer).toBe(true);
    expect(update.failed).toBe(false);
  });

  it('cancels stale checks after logout and ignores late results', async () => {
    let finish;
    request.mockReturnValueOnce(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    await render();
    window.dispatchEvent(new Event('pageshow'));
    expect(request).toHaveBeenCalledTimes(1);
    user.value = null;
    await nextTick();
    expect(request.mock.calls[0][1].signal.aborted).toBe(true);
    finish(response(version));
    await flushPromises();
    expect(update.available).toBeNull();
  });
});
