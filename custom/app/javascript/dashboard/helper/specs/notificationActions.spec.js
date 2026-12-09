import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { reactive, ref, nextTick } from 'vue';
import authAPI from 'dashboard/api/auth';
const alert = vi.hoisted(() => vi.fn());
vi.mock('dashboard/composables', () => ({ useAlert: alert }));
import {
  executeNotificationRead,
  startNotificationActions,
} from '../notificationActions';

describe('recipient-validated notification actions', () => {
  let store;
  let router;
  let api;
  let stop;
  let message;
  const intent = { user_id: 7, account_id: 1, notification_id: 9 };
  beforeEach(() => {
    vi.clearAllMocks();
    store = {
      getters: reactive({
        getCurrentUser: { id: 7 },
        getCurrentAccountId: 1,
        'notifications/getNotificationById': vi.fn(() => ({ id: 9 })),
        getAuthUIFlags: { isFetching: false },
      }),
      dispatch: vi.fn().mockResolvedValue(),
      commit: vi.fn(),
    };
    router = {
      currentRoute: ref({
        params: { accountId: '1' },
        query: { notification_intent: 'nonce' },
      }),
      replace: vi.fn(async ({ query }) => {
        router.currentRoute.value.query = query;
      }),
      push: vi.fn().mockResolvedValue(),
    };
    api = {
      post: vi
        .fn()
        .mockResolvedValue({ data: { id: 9, account_id: 1, read_at: 'now' } }),
    };
    vi.stubGlobal('axios', api);
    vi.stubGlobal(
      'MessageChannel',
      class {
        constructor() {
          this.port1 = { close: vi.fn(), onmessage: null };
          this.port2 = { postMessage: data => this.port1.onmessage({ data }) };
        }
      }
    );
    message = vi.fn((data, ports) => {
      if (data.type === 'consume-notification-intent')
        ports[0].postMessage(intent);
    });
    vi.stubGlobal('navigator', {
      serviceWorker: Object.assign(new EventTarget(), {
        getRegistration: vi.fn().mockResolvedValue({
          active: { postMessage: message },
          getNotifications: vi.fn().mockResolvedValue([]),
        }),
      }),
    });
  });
  afterEach(() => {
    stop?.();
    stop = null;
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it('reports the live dashboard context only while mounted', () => {
    const reply = vi.fn();
    router.currentRoute.value.query = {};
    store.getters.getAuthUIFlags.isFetching = true;
    stop = startNotificationActions(router, store, key => key);
    const query = () =>
      navigator.serviceWorker.dispatchEvent(
        Object.assign(new Event('message'), {
          data: { type: 'notification-window-context' },
          ports: [{ postMessage: reply }],
        })
      );
    query();
    expect(reply).toHaveBeenLastCalledWith({
      path: window.location.pathname,
      userId: 7,
    });
    stop();
    stop = null;
    query();
    expect(reply).toHaveBeenCalledOnce();
  });

  it.each([null, 8, 7])(
    'checks the live session before focusing an exact conversation (server user %s)',
    async id => {
      router.currentRoute.value.query = {};
      vi.spyOn(authAPI, 'getAuthData').mockReturnValue({ client: 'current' });
      api.defaults = { headers: { common: { client: 'current' } } };
      api.get = id
        ? vi.fn().mockResolvedValue({
            data: {
              payload: {
                data: { id, accounts: [{ id: 1, status: 'active' }] },
              },
            },
          })
        : vi.fn().mockRejectedValue(new Error('expired'));
      stop = startNotificationActions(router, store, key => key);
      const reply = vi.fn();
      navigator.serviceWorker.dispatchEvent(
        Object.assign(new Event('message'), {
          data: {
            type: 'notification-window-context',
            conversationPath: window.location.pathname,
          },
          ports: [{ postMessage: reply }],
        })
      );
      await vi.waitFor(() =>
        expect(reply).toHaveBeenCalledWith(
          id === 7
            ? { path: window.location.pathname, userId: 7, verified: true }
            : null
        )
      );
    }
  );

  it('keeps a window with a pending read out of the worker navigation candidates', async () => {
    const reply = vi.fn();
    const query = () =>
      navigator.serviceWorker.dispatchEvent(
        Object.assign(new Event('message'), {
          data: { type: 'notification-window-context' },
          ports: [{ postMessage: reply }],
        })
      );
    let finish;
    api.post.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    store.getters.getAuthUIFlags.isFetching = true;
    stop = startNotificationActions(router, store, key => key);
    query();
    expect(reply).toHaveBeenLastCalledWith(null);
    store.getters.getAuthUIFlags.isFetching = false;
    await vi.waitFor(() => expect(api.post).toHaveBeenCalledOnce());
    query();
    expect(reply).toHaveBeenLastCalledWith(null);
    finish({ data: { account_id: 1, id: 9 } });
    await vi.waitFor(() => {
      query();
      expect(reply).toHaveBeenLastCalledWith({
        path: window.location.pathname,
        userId: 7,
      });
    });
  });

  it('does not execute for another recipient or an unauthenticated session', async () => {
    await expect(
      executeNotificationRead({ ...intent, user_id: 8 }, store)
    ).rejects.toThrow('recipient');
    store.getters.getCurrentUser = {};
    await expect(executeNotificationRead(intent, store)).rejects.toThrow(
      'recipient'
    );
    expect(api.post).not.toHaveBeenCalled();
  });
  it('waits for session loading and applies only successful reads', async () => {
    store.getters.getAuthUIFlags.isFetching = true;
    stop = startNotificationActions(router, store, key => key);
    await nextTick();
    expect(api.post).not.toHaveBeenCalled();
    store.getters.getAuthUIFlags.isFetching = false;
    await vi.waitFor(() => expect(api.post).toHaveBeenCalled());
    expect(api.post).toHaveBeenCalledWith(
      '/api/v1/accounts/1/notification_actions/9/read',
      {},
      { timeout: 10000 }
    );
    expect(store.dispatch).toHaveBeenCalledWith('notifications/unReadCount');
    expect(store.commit).toHaveBeenCalledWith(
      'notifications/READ_NOTIFICATION',
      {
        id: 9,
        read_at: 'now',
      }
    );
    expect(store.dispatch).not.toHaveBeenCalledWith('notifications/index');
  });
  it.each([false, true])(
    'handles a second read during a pending request (first fails: %s)',
    async fails => {
      let finish;
      api.post.mockImplementationOnce(
        () =>
          new Promise((resolve, reject) => {
            finish = () =>
              fails
                ? reject(new Error('read failed'))
                : resolve({ data: { ...intent, id: 9 } });
          })
      );
      message.mockImplementation(
        ({ type, nonce }, [port] = []) =>
          type === 'consume-notification-intent' &&
          port.postMessage(
            nonce === 'nonce'
              ? intent
              : { ...intent, account_id: 2, notification_id: 12 }
          )
      );
      stop = startNotificationActions(router, store, key => key);
      await vi.waitFor(() => expect(api.post).toHaveBeenCalledTimes(1));
      router.currentRoute.value = {
        params: { accountId: '2' },
        query: { notification_intent: 'second', filter: 'mine' },
      };
      await nextTick();
      finish();
      await vi.waitFor(() => expect(api.post).toHaveBeenCalledTimes(2));
      expect(api.post.mock.calls.map(([url]) => url)).toEqual([
        '/api/v1/accounts/1/notification_actions/9/read',
        '/api/v1/accounts/2/notification_actions/12/read',
      ]);
      expect(router.currentRoute.value.query).toMatchObject({
        filter: 'mine',
        notification_intent: undefined,
      });
    }
  );

  it('refreshes just the unread count for a notification outside the loaded page', async () => {
    store.getters['notifications/getNotificationById'].mockReturnValue({});
    await executeNotificationRead(intent, store);
    expect(store.commit).not.toHaveBeenCalled();
    expect(store.dispatch.mock.calls).toEqual([['notifications/unReadCount']]);
  });

  it('consumes unauthenticated intents and never auto-marks after login', async () => {
    store.getters.getCurrentUser = {};
    stop = startNotificationActions(router, store, key => key);
    await vi.waitFor(() =>
      expect(router.push).toHaveBeenCalledWith({ name: 'login' })
    );
    store.getters.getCurrentUser = { id: 7 };
    await nextTick();
    expect(api.post).not.toHaveBeenCalled();
    expect(router.currentRoute.value.query.notification_intent).toBeUndefined();
  });
  it('shows delivery failures and makes no optimistic changes', async () => {
    api.post.mockRejectedValue(new Error('permission revoked'));
    stop = startNotificationActions(router, store, key => key);
    await vi.waitFor(() =>
      expect(alert).toHaveBeenCalledWith(
        'PROFILE_SETTINGS.FORM.NOTIFICATIONS.ACTION_READ_ERROR'
      )
    );
    expect(store.dispatch).not.toHaveBeenCalled();
  });
  it('rejects untrusted or expired URL intents', async () => {
    message.mockImplementation((data, [port]) => port.postMessage(null));
    stop = startNotificationActions(router, store, key => key);
    await vi.waitFor(() => expect(alert).toHaveBeenCalled());
    expect(api.post).not.toHaveBeenCalled();
  });
});
