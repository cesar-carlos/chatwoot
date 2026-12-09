import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
const authCookie = vi.hoisted(() => vi.fn(() => 'session'));
vi.mock('js-cookie', () => ({ default: { get: authCookie } }));
import {
  cleanupPushOnLogout,
  ensurePushSubscription,
  pushPreferenceStorageKey,
  requestAndSubscribe,
} from '../pushHelper';
import { startPushSession } from '../pushSession';
import { waitForActiveWorker } from '../serviceWorker';
import { logoutWithPushCleanup } from '../pushLogout';

describe('notification session lifecycle', () => {
  let registration;
  let subscription;
  let api;
  beforeEach(() => {
    startPushSession();
    authCookie.mockReturnValue(JSON.stringify({ uid: 'agent@example.com' }));
    localStorage.clear();
    subscription = {
      endpoint: 'https://push.example.test/current',
      options: { applicationServerKey: new Uint8Array([1, 2, 3]) },
      getKey: () => new Uint8Array([4, 5, 6]),
      unsubscribe: vi.fn().mockResolvedValue(true),
    };
    registration = {
      active: { state: 'activated' },
      pushManager: {
        getSubscription: vi.fn().mockResolvedValue(subscription),
        subscribe: vi.fn().mockResolvedValue(subscription),
      },
    };
    api = {
      post: vi.fn().mockResolvedValue({}),
      delete: vi.fn().mockResolvedValue({}),
    };
    vi.stubGlobal('axios', api);
    window.matchMedia = vi.fn(() => ({ matches: false }));
    window.chatwootConfig = { vapidPublicKey: new Uint8Array([1, 2, 3]) };
    Object.defineProperty(window, 'isSecureContext', {
      configurable: true,
      value: true,
    });
    vi.stubGlobal('Notification', { permission: 'granted' });
    vi.stubGlobal('PushManager', class {});
    vi.stubGlobal('navigator', {
      userAgent: 'Chrome',
      platform: 'Linux',
      serviceWorker: {
        register: vi.fn().mockResolvedValue(registration),
        getRegistration: vi.fn().mockResolvedValue(registration),
      },
    });
  });
  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
  });

  it('waits for the exact registration to activate before subscribing', async () => {
    const worker = new EventTarget();
    worker.state = 'installing';
    const inactive = new EventTarget();
    inactive.installing = worker;
    inactive.pushManager = registration.pushManager;
    inactive.pushManager.getSubscription.mockResolvedValue(null);
    navigator.serviceWorker.register.mockResolvedValue(inactive);
    const pending = requestAndSubscribe();
    await vi.waitFor(() =>
      expect(navigator.serviceWorker.register).toHaveBeenCalled()
    );
    expect(registration.pushManager.subscribe).not.toHaveBeenCalled();
    worker.state = 'activated';
    inactive.active = worker;
    worker.dispatchEvent(new Event('statechange'));
    await expect(pending).resolves.toMatchObject({ status: 'subscribed' });
    expect(registration.pushManager.subscribe).toHaveBeenCalledOnce();
  });

  it('releases the push queue when registration stalls and ignores a late registration', async () => {
    vi.useFakeTimers();
    let finishRegistration;
    navigator.serviceWorker.register.mockReturnValueOnce(
      new Promise(resolve => {
        finishRegistration = resolve;
      })
    );
    const first = requestAndSubscribe().catch(error => error);
    const second = requestAndSubscribe();
    await vi.advanceTimersByTimeAsync(10000);
    finishRegistration(registration);

    expect(await first).toMatchObject({ code: 'PUSH_WORKER_TIMEOUT' });
    await expect(second).resolves.toMatchObject({ status: 'subscribed' });
    expect(registration.pushManager.getSubscription).toHaveBeenCalledOnce();
    expect(api.post).toHaveBeenCalledOnce();
  });

  it('uses the remaining registration deadline for activation and releases listeners', async () => {
    vi.useFakeTimers();
    const worker = new EventTarget();
    worker.state = 'installing';
    const inactive = new EventTarget();
    inactive.installing = worker;
    const removeWorkerListener = vi.spyOn(worker, 'removeEventListener');
    const removeRegistrationListener = vi.spyOn(
      inactive,
      'removeEventListener'
    );
    const delayedRegistration = new Promise(resolve => {
      setTimeout(() => resolve(inactive), 7000);
    });
    const pending = waitForActiveWorker(delayedRegistration);
    const assertion = expect(pending).rejects.toThrow('activation timed out');

    await vi.advanceTimersByTimeAsync(9999);
    expect(removeRegistrationListener).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(1);
    await assertion;
    expect(removeWorkerListener).toHaveBeenCalledWith(
      'statechange',
      expect.any(Function)
    );
    expect(removeRegistrationListener).toHaveBeenCalledWith(
      'updatefound',
      expect.any(Function)
    );
  });

  it('aborts stalled synchronization and allows logout without waiting for that queue', async () => {
    let signal;
    api.post.mockImplementation(
      (url, body, options) =>
        new Promise((resolve, reject) => {
          signal = options.signal;
          signal.addEventListener('abort', () =>
            reject(new Error('cancelled'))
          );
        })
    );
    const sync = requestAndSubscribe().catch(error => error);
    await vi.waitFor(() => expect(api.post).toHaveBeenCalled());
    const clear = vi.fn();
    await logoutWithPushCleanup('/auth/sign_out', clear);
    expect(signal.aborted).toBe(true);
    expect(subscription.unsubscribe).toHaveBeenCalledOnce();
    expect(clear).toHaveBeenCalledOnce();
    expect((await sync).message).toBe('cancelled');
    expect(localStorage.getItem('chatwoot_push_enabled')).toBeNull();
  });

  it('rejects an ignored cancellation response without persisting late opt-in', async () => {
    let resolve;
    api.post.mockImplementation(
      () =>
        new Promise(done => {
          resolve = done;
        })
    );
    const pending = requestAndSubscribe().catch(error => error);
    await vi.waitFor(() => expect(api.post).toHaveBeenCalled());
    await cleanupPushOnLogout();
    resolve({});
    expect((await pending).message).toContain('expired session');
    expect(localStorage.getItem('chatwoot_push_enabled')).toBeNull();
    expect(() => requestAndSubscribe()).toThrow('session is ending');
  });

  it.each(['true', 'false'])(
    'keeps the %s push preference across logout instead of recording an opt-out',
    async preference => {
      const currentKey = pushPreferenceStorageKey('agent@example.com');
      localStorage.setItem('chatwoot_push_enabled', preference);
      localStorage.setItem(currentKey, preference);

      await cleanupPushOnLogout();

      expect(localStorage.getItem('chatwoot_push_enabled')).toBe(preference);
      expect(localStorage.getItem(currentKey)).toBe(preference);
    }
  );

  it('subscribes the device again after logout and a new login', async () => {
    await requestAndSubscribe();
    await cleanupPushOnLogout();
    // The browser subscription disappeared with logout or an uninstall.
    registration.pushManager.getSubscription.mockResolvedValue(null);
    registration.pushManager.subscribe.mockClear();
    api.post.mockClear();
    startPushSession();

    await expect(ensurePushSubscription()).resolves.toMatchObject({
      status: 'subscribed',
    });
    expect(registration.pushManager.subscribe).toHaveBeenCalledOnce();
    expect(api.post).toHaveBeenCalledOnce();
  });

  it('does not subscribe a never-enabled device after logout and login', async () => {
    await cleanupPushOnLogout();
    registration.pushManager.getSubscription.mockResolvedValue(null);
    startPushSession();

    await expect(ensurePushSubscription()).resolves.toMatchObject({
      status: 'unsubscribed',
    });
    expect(registration.pushManager.subscribe).not.toHaveBeenCalled();
  });

  it('limits total logout cleanup to ten seconds and attempts local cleanup first', async () => {
    vi.useFakeTimers();
    api.delete.mockImplementation((url, options) => {
      if (url === '/auth/sign_out') return Promise.resolve({});
      return new Promise((resolve, reject) => {
        options.signal.addEventListener('abort', () =>
          reject(new Error('cancelled'))
        );
      });
    });
    const clear = vi.fn();
    const pending = logoutWithPushCleanup('/auth/sign_out', clear);
    const logger = vi.spyOn(console, 'error').mockImplementation(() => {});
    await vi.advanceTimersByTimeAsync(10000);
    await pending;
    expect(subscription.unsubscribe).toHaveBeenCalled();
    expect(clear).toHaveBeenCalled();
    expect(logger).toHaveBeenCalledWith(
      'Browser push cleanup failed during logout'
    );
  });

  it('bounds synchronization requests with timeout and abort', async () => {
    vi.useFakeTimers();
    let signal;
    api.post.mockImplementation(
      (url, body, options) =>
        new Promise((resolve, reject) => {
          signal = options.signal;
          signal.addEventListener('abort', () => reject(new Error('timeout')));
        })
    );
    const pending = requestAndSubscribe().catch(error => error);
    await vi.advanceTimersByTimeAsync(10001);
    expect(signal.aborted).toBe(true);
    expect((await pending).message).toBe('timeout');
  });
});
