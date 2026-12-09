/* eslint-disable no-restricted-globals */
/* globals clients */
const pendingIntents = new Map();
const NOTIFICATION_INTENT_TTL_MS = 60000;
const LOGIN_HANDOFF_TTL_MS = 10 * 60 * 1000;
const WINDOW_CONTEXT_TIMEOUT_MS = 400;
// Content-free fallback: malformed messages must not become silent pushes on iOS.
// The worker has no i18n runtime, so the two supported locales live here.
const FALLBACK_TEXT = {
  en: {
    title: 'New notification',
    body: 'Open the app to view your notifications.',
  },
  pt: {
    title: 'Nova notificação',
    body: 'Abra o aplicativo para ver suas notificações.',
  },
};
const fallbackNotification = () => ({
  ...(/^pt\b/i.test(self.navigator?.language)
    ? FALLBACK_TEXT.pt
    : FALLBACK_TEXT.en),
  url: '/app',
});
const pendingNotifications = new Map();
const noticeKey = data => `${data.account_id}:${data.notification_id}`;
const positiveId = value =>
  /^[1-9]\d*$/.test(String(value)) && Number.isSafeInteger(Number(value));

const safeTargetUrl = rawUrl => {
  try {
    const url = new URL(rawUrl || '/', self.location.origin);
    if (url.origin === self.location.origin) return url.href;
  } catch (error) {
    // Invalid or cross-origin payloads never navigate away from the installation.
  }
  return new URL('/', self.location.origin).href;
};
const accountFromPath = path =>
  path.match(/^\/app\/accounts\/(\d+)(?:\/|$)/)?.[1];
const dashboardAccountId = rawUrl => {
  try {
    return accountFromPath(new URL(rawUrl).pathname);
  } catch (error) {
    return null;
  }
};
const realNotification = data =>
  ['user_id', 'account_id', 'notification_id'].every(key =>
    positiveId(data[key])
  ) && dashboardAccountId(safeTargetUrl(data.url)) === String(data.account_id);

self.addEventListener('push', event => {
  let data;
  try {
    data = event.data?.json();
  } catch (error) {
    data = null;
  }
  if (!data || typeof data.title !== 'string' || !data.title.trim()) {
    data = fallbackNotification();
    // eslint-disable-next-line no-console
    console.warn('Push notification fallback result=invalid_payload');
  }
  const actions = realNotification(data)
    ? [
        {
          action: 'open_conversation',
          title: data.action_labels?.open || 'Open conversation',
        },
        {
          action: 'mark_read',
          title: data.action_labels?.read || 'Mark as read',
        },
      ].slice(0, self.Notification?.maxActions ?? 0)
    : [];
  // WebKit may not expose Notification.tag. Keep the opaque diagnostic ID in data too.
  const testTag =
    typeof data.tag === 'string' && data.tag.startsWith('push-test-')
      ? data.tag
      : null;
  const pending = { data, dismissed: false };
  pendingNotifications.set(noticeKey(data), pending);
  event.waitUntil(
    (async () => {
      try {
        const options = {
          body: typeof data.body === 'string' ? data.body : undefined,
          icon: typeof data.icon === 'string' ? data.icon : undefined,
          tag: typeof data.tag === 'string' ? data.tag : undefined,
          actions,
          data: {
            ...(testTag && { testTag }),
            url: safeTargetUrl(data.url),
            user_id: data.user_id,
            account_id: data.account_id,
            notification_id: data.notification_id,
            conversation_id: new URL(safeTargetUrl(data.url)).pathname.match(
              /\/conversations\/(\d+)(?:\/|$)/
            )?.[1],
          },
        };
        try {
          await self.registration.showNotification(data.title, options);
        } catch (error) {
          // Remove optional fields and actions if the normal display failed.
          // eslint-disable-next-line no-console
          console.warn('Push notification fallback result=display_failed');
          const fallback = fallbackNotification();
          await self.registration.showNotification(fallback.title, {
            body: fallback.body,
            data: {
              ...(realNotification(data)
                ? options.data
                : { url: safeTargetUrl(fallback.url) }),
              ...(testTag && { testTag, fallback: true }),
            },
          });
        }
        if (pending.dismissed) {
          const notifications = await self.registration.getNotifications({
            tag: data.tag,
          });
          notifications
            .filter(
              notification =>
                noticeKey(notification.data || {}) === noticeKey(data)
            )
            .forEach(notification => notification.close());
        }
      } finally {
        if (pendingNotifications.get(noticeKey(data)) === pending)
          pendingNotifications.delete(noticeKey(data));
      }
    })()
  );
});

// Client.url can still point at the account that originally loaded the SPA.
const currentDashboard = (client, conversationPath) =>
  new Promise(resolve => {
    const channel = new MessageChannel();
    let timeout;
    const finish = state => {
      clearTimeout(timeout);
      channel.port1.close();
      resolve(
        typeof state?.path === 'string'
          ? {
              client,
              path: state.path,
              userId: state.userId,
              verified: state.verified,
            }
          : null
      );
    };
    timeout = setTimeout(() => finish(null), WINDOW_CONTEXT_TIMEOUT_MS);
    channel.port1.onmessage = event => finish(event.data);
    try {
      client.postMessage(
        { type: 'notification-window-context', conversationPath },
        [channel.port2]
      );
    } catch {
      finish(null);
    }
  });

// A login may finish in either notification window. Publish the latest click
// in worker order before opening its page, independently of dashboard load time.
const rememberLoginTarget = async (url, recipient) => {
  try {
    const cache = await self.caches.open(
      `chatwoot-notification-login-v1:${recipient}`
    );
    const previous = await cache.keys();
    await Promise.all(previous.map(key => cache.delete(key)));
    const key = new URL(url.pathname, self.location.origin);
    const clickId = self.crypto.randomUUID();
    key.searchParams.set('notification_recipient', String(recipient));
    key.searchParams.set('notification_click', clickId);
    await cache.put(
      key.href,
      new Response(String(Date.now() + LOGIN_HANDOFF_TTL_MS))
    );
    url.searchParams.set('notification_click', clickId);
    return () => cache.delete(key.href);
  } catch {
    // A fresh session can open the link directly. An unverified login handoff must expire.
    url.searchParams.set('notification_click', 'unavailable');
    return null;
  }
};

const openConversation = async (url, recipient, conversationClick) => {
  const forgetClick = conversationClick
    ? await rememberLoginTarget(url, recipient)
    : null;
  try {
    const windows = await clients.matchAll({
      type: 'window',
      includeUncontrolled: true,
    });
    const dashboards = windows.filter(client => {
      const initial = new URL(client.url);
      return (
        client.frameType !== 'nested' &&
        initial.origin === self.location.origin &&
        /^\/app(?:\/|$)/.test(initial.pathname)
      );
    });
    const replies = await Promise.all(
      dashboards.map(client =>
        currentDashboard(client, conversationClick ? url.pathname : null)
      )
    );
    const eligible = replies.filter(
      state =>
        state && (!recipient || String(state.userId) === String(recipient))
    );
    // Focusing the exact conversation preserves drafts and scroll position.
    if (
      !url.hash &&
      conversationClick &&
      url.searchParams.size === 2 &&
      url.searchParams.has('notification_recipient')
    ) {
      const alreadyOpen = eligible.find(
        state => state.verified && state.path === url.pathname
      );
      if (alreadyOpen && (await alreadyOpen.client.focus())) {
        await forgetClick?.();
        return;
      }
    }
    const account = dashboardAccountId(url.href);
    const target =
      (account &&
        eligible.find(state => accountFromPath(state.path) === account)) ||
      eligible.find(state => ['/app', '/app/'].includes(state.path));
    if (target) {
      const navigated = await target.client.navigate(url.href);
      if (navigated && (await navigated.focus())) return;
    }
  } catch {
    // A closed or suspended client must not lose the click.
  }
  try {
    await clients.openWindow(url.href);
  } catch (error) {
    await forgetClick?.();
    throw error;
  }
};

// Each click rechecks the live windows after the preceding focus or open settles.
let navigation = Promise.resolve();
const enqueueNavigation = (url, recipient, conversationClick = false) => {
  const open = () => openConversation(url, recipient, conversationClick);
  navigation = navigation.then(open, open);
  return navigation;
};

self.addEventListener('notificationclick', event => {
  event.notification.close();
  const data = event.notification.data || {};
  const url = new URL(safeTargetUrl(data.url));
  if (
    data.account_id &&
    dashboardAccountId(url.href) !== String(data.account_id)
  ) {
    event.waitUntil(enqueueNavigation(new URL('/app', self.location.origin)));
    return;
  }
  if (event.action === 'mark_read' && realNotification(data)) {
    // A one-use in-memory intent is not an authentication credential. Arbitrary
    // external URLs cannot trigger a write by guessing recipient IDs.
    const nonce = self.crypto.randomUUID();
    // Keep the worker alive while a cold dashboard loads and requests the intent.
    const consumed = new Promise(resolve => {
      const timer = setTimeout(() => {
        pendingIntents.delete(nonce);
        resolve();
      }, NOTIFICATION_INTENT_TTL_MS);
      pendingIntents.set(nonce, {
        data,
        expires: Date.now() + NOTIFICATION_INTENT_TTL_MS,
        consume: () => {
          clearTimeout(timer);
          pendingIntents.delete(nonce);
          resolve();
        },
      });
    });
    // Opening a conversation here would also mark its other notices as seen.
    url.pathname = `/app/accounts/${data.account_id}/inbox-view`;
    url.search = '';
    url.hash = '';
    url.searchParams.set('notification_intent', nonce);
    event.waitUntil(consumed);
    event.waitUntil(
      enqueueNavigation(url, data.user_id).catch(error => {
        pendingIntents.get(nonce)?.consume();
        throw error;
      })
    );
    return;
  }
  if (
    realNotification(data) &&
    /^\/app\/accounts\/\d+\/conversations\/\d+\/?$/.test(url.pathname)
  ) {
    url.searchParams.set('notification_recipient', String(data.user_id));
    event.waitUntil(enqueueNavigation(url, data.user_id, true));
    return;
  }
  event.waitUntil(enqueueNavigation(url, data.user_id));
});

self.addEventListener('message', event => {
  if (event.data?.type === 'notifications-read') {
    const receipt = event.data.receipt;
    if (!receipt || !positiveId(receipt.account_id)) return;
    const matches = data =>
      String(data.account_id) === String(receipt.account_id) &&
      (!receipt.user_id || String(data.user_id) === String(receipt.user_id)) &&
      (receipt.notification_id
        ? String(data.notification_id) === String(receipt.notification_id)
        : positiveId(receipt.through_notification_id) &&
          Number(data.notification_id) <=
            Number(receipt.through_notification_id)) &&
      (!receipt.conversation_display_id ||
        String(
          new URL(safeTargetUrl(data.url)).pathname.match(
            /\/conversations\/(\d+)(?:\/|$)/
          )?.[1]
        ) === String(receipt.conversation_display_id));
    pendingNotifications.forEach(pending => {
      if (matches(pending.data)) pending.dismissed = true;
    });
    return;
  }
  if (event.data?.type !== 'consume-notification-intent') return;
  const nonce = event.data.nonce;
  const intent = pendingIntents.get(nonce);
  const sourceUrl = event.source?.url && safeTargetUrl(event.source.url);
  const valid =
    intent &&
    intent.expires >= Date.now() &&
    sourceUrl &&
    new URL(sourceUrl).origin === self.location.origin &&
    dashboardAccountId(sourceUrl) === String(intent.data.account_id);
  if (valid) intent.consume();
  event.ports[0]?.postMessage(valid ? intent.data : null);
});
