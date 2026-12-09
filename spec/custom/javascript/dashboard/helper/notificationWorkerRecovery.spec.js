import { notificationClickRoute } from 'customDashboard/helper/notificationClickRoute';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { flushPromises } from '@vue/test-utils';

describe('mobile push worker recovery', () => {
  let listener;
  let click;
  let message;
  let show;
  let warning;
  beforeEach(async () => {
    vi.resetModules();
    show = vi.fn().mockResolvedValue();
    warning = vi.spyOn(console, 'warn').mockImplementation(() => {});
    vi.stubGlobal('self', {
      Notification: { maxActions: 2 },
      location: { origin: 'https://chat.example.test' },
      registration: { showNotification: show },
      addEventListener: (name, handler) => {
        if (name === 'push') listener = handler;
        if (name === 'notificationclick') click = handler;
        if (name === 'message') message = handler;
      },
    });
    await import('customDashboard/helper/notificationWorker');
  });
  afterEach(() => {
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });
  const deliver = async (payload, invalidJson = false) => {
    const event = {
      data: {
        json: () => {
          if (invalidJson) throw new SyntaxError('private-message-content');
          return payload;
        },
      },
      waitUntil: vi.fn(),
    };
    listener(event);
    await event.waitUntil.mock.calls[0][0];
  };

  it.each([
    null,
    [],
    {},
    { title: '   ', body: 'private-message-content', url: 'https://evil.test' },
  ])(
    'shows a safe visible fallback for malformed payload %j',
    async payload => {
      await deliver(payload);
      expect(show).toHaveBeenCalledOnce();
      const [title, options] = show.mock.calls[0];
      expect(title).toBe('New notification');
      expect(options.actions).toEqual([]);
      expect(options.data.url).toBe('https://chat.example.test/app');
      expect(options.data.notification_id).toBeUndefined();
      expect(JSON.stringify(options)).not.toContain('private-message-content');
      expect(warning).toHaveBeenCalledWith(
        'Push notification fallback result=invalid_payload'
      );
    }
  );

  it.each([
    ['pt-BR', 'Nova notificação'],
    ['pt', 'Nova notificação'],
    ['en-US', 'New notification'],
    ['es', 'New notification'],
  ])('localizes the generic fallback for %s', async (language, expected) => {
    vi.resetModules();
    vi.stubGlobal('self', {
      navigator: { language },
      Notification: { maxActions: 2 },
      location: { origin: 'https://chat.example.test' },
      registration: { showNotification: show },
      addEventListener: (name, handler) => {
        if (name === 'push') listener = handler;
      },
    });
    await import('customDashboard/helper/notificationWorker');

    await deliver(null);

    expect(show.mock.calls[0][0]).toBe(expected);
  });

  it('handles invalid JSON without logging its contents', async () => {
    await deliver(null, true);
    expect(show).toHaveBeenCalledOnce();
    expect(JSON.stringify(warning.mock.calls)).not.toContain(
      'private-message-content'
    );
  });

  it('falls back once when showing the normal notification fails', async () => {
    show.mockRejectedValueOnce(new Error('private-endpoint'));
    await deliver({
      title: 'New message',
      body: 'private-message-content',
      url: '/app/accounts/1/conversations/2',
    });
    expect(show).toHaveBeenCalledTimes(2);
    expect(show.mock.calls[1]).toEqual([
      'New notification',
      {
        body: 'Open the app to view your notifications.',
        data: { url: 'https://chat.example.test/app' },
      },
    ]);
    expect(JSON.stringify(warning.mock.calls)).not.toContain(
      'private-endpoint'
    );
  });

  it.each([false, true])(
    'opens the recipient conversation with the app closed, including after a display fallback (%s)',
    async fallback => {
      const openWindow = vi.fn().mockResolvedValue(null);
      vi.stubGlobal('clients', {
        matchAll: vi.fn().mockResolvedValue([]),
        openWindow,
      });
      if (fallback) show.mockRejectedValueOnce(new Error('display failed'));
      await deliver({
        title: 'Message',
        url: '/app/accounts/2/conversations/22',
        user_id: 7,
        account_id: 2,
        notification_id: 9,
      });
      const { data } = show.mock.calls.at(-1)[1];
      const event = {
        notification: { data, close: vi.fn() },
        waitUntil: vi.fn(),
      };
      click(event);
      await event.waitUntil.mock.calls[0][0];
      expect(openWindow.mock.calls).toEqual([
        [
          'https://chat.example.test/app/accounts/2/conversations/22?notification_recipient=7&notification_click=unavailable',
        ],
      ]);
    }
  );

  const tap = (account, conversation) => {
    const event = {
      notification: {
        data: {
          url: `/app/accounts/${account}/conversations/${conversation}`,
          account_id: account,
          user_id: 7,
          notification_id: conversation,
        },
        close: vi.fn(),
      },
      waitUntil: vi.fn(),
    };
    click(event);
    return Promise.all(event.waitUntil.mock.calls.map(([work]) => work));
  };

  it.each([
    [1, 23],
    [2, 22],
  ])(
    'finishes both opens in tap order when the second targets %i/%i',
    async (account, conversation) => {
      const opened = [];
      let release;
      const delay = new Promise(resolve => {
        release = resolve;
      });
      const openWindow = vi.fn(async href => {
        if (href.includes('/1/conversations/22?')) await delay;
        opened.push(href);
      });
      vi.stubGlobal('clients', {
        matchAll: vi.fn().mockResolvedValue([]),
        openWindow,
      });
      const first = tap(1, 22);
      await vi.waitFor(() => expect(openWindow).toHaveBeenCalledOnce());
      const second = tap(account, conversation);
      await flushPromises();
      release();
      await Promise.all([first, second]);
      expect(opened).toEqual([
        'https://chat.example.test/app/accounts/1/conversations/22?notification_recipient=7&notification_click=unavailable',
        `https://chat.example.test/app/accounts/${account}/conversations/${conversation}?notification_recipient=7&notification_click=unavailable`,
      ]);
    }
  );

  it.each([
    [1, 23, [1, 2], 7, true],
    [2, 22, [1, 2], 7, true],
    [2, 22, [1], 7, false],
    [2, 22, [1, 2], 8, false],
  ])(
    'resumes the last of two logged-out clicks for account %i conversation %i and memberships %j as user %i',
    async (account, conversation, memberships, id, authorized) => {
      const entries = new Map();
      const cache = {
        keys: async () => Array.from(entries.keys(), url => ({ url })),
        put: async (url, response) => {
          entries.set(url, response);
        },
        match: async key => entries.get(key.url)?.clone(),
        delete: async key => entries.delete(key.url || key),
      };
      const storage = { open: vi.fn(async () => cache) };
      globalThis.self.caches = storage;
      globalThis.self.crypto = {
        randomUUID: vi
          .fn()
          .mockReturnValueOnce('first')
          .mockReturnValueOnce('second'),
      };
      vi.stubGlobal('caches', storage);
      const openWindow = vi.fn().mockResolvedValue(null);
      vi.stubGlobal('clients', {
        matchAll: vi.fn().mockResolvedValue([]),
        openWindow,
      });
      await Promise.all([tap(1, 22), tap(account, conversation)]);
      const [first, second] = openWindow.mock.calls.map(([href]) => {
        const url = new URL(href);
        const [, accountId, conversationId] = url.pathname.match(
          /accounts\/(\d+)\/conversations\/(\d+)/
        );
        return {
          name: 'inbox_conversation',
          params: { accountId, conversation_id: conversationId },
          query: Object.fromEntries(url.searchParams),
        };
      });
      expect(second.query.notification_click).toBe('second');
      const home = { name: 'home' };
      const user = {
        id,
        accounts: memberships.map(accountId => ({
          id: accountId,
          status: 'active',
        })),
      };
      // Separate tab storage, shared worker cache. The first tab's validation can finish last.
      const beginLogin = async route => {
        sessionStorage.clear();
        expect(await notificationClickRoute(route, false, {})).toBeNull();
        return sessionStorage.getItem('chatwoot:notification-login-target');
      };
      const tabTwo = await beginLogin(second);
      const tabOne = await beginLogin(first);
      const completeLogin = tab => {
        sessionStorage.setItem('chatwoot:notification-login-target', tab);
        return notificationClickRoute(home, true, user);
      };
      sessionStorage.clear();
      expect(await notificationClickRoute(home, true, user)).toBeNull();
      const results = await Promise.all([
        completeLogin(tabOne),
        completeLogin(tabTwo),
      ]);
      const conversations = results.filter(
        route => route?.name === 'inbox_conversation'
      );
      expect(conversations).toEqual(
        authorized
          ? [
              {
                name: 'inbox_conversation',
                params: second.params,
                replace: true,
              },
            ]
          : []
      );
      expect(await notificationClickRoute(home, true, user)).toBeNull();
    }
  );

  it('dismisses both in-flight copies after a read, including an untagged fallback', async () => {
    const data = {
      title: 'Message',
      tag: 'notice-12',
      account_id: 2,
      notification_id: 12,
      user_id: 7,
      url: '/app/accounts/2/conversations/22',
    };
    const displayed = [];
    const pending = [];
    show.mockImplementation(
      (title, options) =>
        new Promise((resolve, reject) => {
          pending.push({
            fail: reject,
            display: () => {
              displayed.push({ ...options, close: vi.fn() });
              resolve();
            },
          });
        })
    );
    const keep = {
      data: { ...data, notification_id: 13 },
      tag: 'notice-13',
      close: vi.fn(),
    };
    displayed.push(keep);
    globalThis.self.registration.getNotifications = vi.fn(
      async ({ tag } = {}) => displayed.filter(item => !tag || item.tag === tag)
    );
    const first = deliver(data);
    const second = deliver(data);
    message({
      data: {
        type: 'notifications-read',
        receipt: { account_id: 2, user_id: 7, through_notification_id: 12 },
      },
    });
    pending[0].display();
    await first;
    expect(displayed[1].close).toHaveBeenCalled();
    pending[1].fail(new Error('optional fields rejected'));
    await vi.waitFor(() => expect(pending).toHaveLength(3));
    pending[2].display();
    await second;
    expect(displayed[2].close).toHaveBeenCalled();
    expect(keep.close).not.toHaveBeenCalled();
  });

  it('opens the second conversation even if the first window fails to open', async () => {
    const openWindow = vi
      .fn()
      .mockRejectedValueOnce(new Error('window closed'))
      .mockResolvedValue(null);
    vi.stubGlobal('clients', {
      matchAll: vi.fn().mockResolvedValue([]),
      openWindow,
    });
    const first = expect(tap(1, 22)).rejects.toThrow('window closed');
    await Promise.all([first, tap(2, 22)]);
    expect(openWindow).toHaveBeenLastCalledWith(
      'https://chat.example.test/app/accounts/2/conversations/22?notification_recipient=7&notification_click=unavailable'
    );
  });

  it('keeps the test identity on both displays without copying content into the fallback', async () => {
    const tag = 'push-test-123';
    show.mockRejectedValueOnce(new Error('icon unavailable'));
    await deliver({ title: 'Diagnostic', body: 'private body', tag });
    expect(show.mock.calls[0][1].data.testTag).toBe(tag);
    expect(show.mock.calls[1][1]).toMatchObject({
      data: { testTag: tag, fallback: true },
    });
    expect(JSON.stringify(show.mock.calls[1])).not.toContain('private body');
  });

  it('does not loop or claim success when the OS rejects both displays', async () => {
    show.mockRejectedValue(new Error('Notifications unavailable'));
    await expect(deliver({ title: 'New message' })).rejects.toThrow(
      'Notifications unavailable'
    );
    expect(show).toHaveBeenCalledTimes(2);
  });
});
