const storageKey = 'chatwoot:notification-login-target';
const loginWindowMs = 10 * 60 * 1000;
const positiveId = value =>
  typeof value === 'string' && /^[1-9]\d*$/.test(value);

const clickedTarget = to => {
  if (
    to.name !== 'inbox_conversation' ||
    to.query?.notification_recipient === undefined
  )
    return null;
  return {
    recipient: to.query.notification_recipient,
    account: to.params.accountId,
    conversation: to.params.conversation_id,
    click: to.query.notification_click,
  };
};

const readTabTarget = (consume = false) => {
  try {
    const raw = sessionStorage.getItem(storageKey);
    if (consume) sessionStorage.removeItem(storageKey);
    return JSON.parse(raw);
  } catch {
    return null;
  }
};

export const hasNotificationLoginTarget = userId => {
  const pending = readTabTarget();
  return pending?.expires > Date.now() && pending.recipient === String(userId);
};

// Session validation can redirect on a 401 before the first router guard runs.
export const rememberNotificationClick = to => {
  if (to.query?.notification_intent) {
    readTabTarget(true);
    return;
  }
  const target = clickedTarget(to);
  if (!target) return;
  try {
    sessionStorage.setItem(
      storageKey,
      JSON.stringify({ ...target, expires: Date.now() + loginWindowMs })
    );
  } catch {
    // Login still proceeds when tab storage is unavailable.
  }
};

// Only a tab involved in the sign-in has a handoff. Deleting the unique cache
// key claims that click across tabs, even when both finish login together.
const claimClick = async (target, direct) => {
  try {
    const cache = await window.caches.open(
      `chatwoot-notification-login-v1:${target.recipient}`
    );
    const [key] = await cache.keys();
    if (!key) return null;
    const url = new URL(key.url);
    if (direct && url.searchParams.get('notification_click') !== target.click)
      return null;
    const response = await cache.match(key);
    if (!response || !(await cache.delete(key))) return null;
    const expires = Number(await response.text());
    const path = url.pathname.match(
      /^\/app\/accounts\/(\d+)\/conversations\/(\d+)\/?$/
    );
    if (
      !path ||
      !(expires > Date.now()) ||
      url.searchParams.get('notification_recipient') !== target.recipient
    )
      return null;
    return {
      recipient: target.recipient,
      account: path[1],
      conversation: path[2],
    };
  } catch {
    return null;
  }
};

export const notificationClickRoute = async (to, loggedIn, user) => {
  if (!loggedIn || to.query?.notification_intent) {
    rememberNotificationClick(to);
    return null;
  }
  const direct = clickedTarget(to);
  const pending = readTabTarget(true);
  if (
    !direct &&
    (!pending ||
      !(pending.expires > Date.now()) ||
      (to.name && to.name !== 'home'))
  )
    return null;
  let target = direct || pending;
  const dashboard = { path: '/app/', replace: true };
  if (!positiveId(target.recipient) || target.recipient !== String(user?.id))
    return dashboard;
  if (target.click === 'unavailable') {
    if (!direct) return null;
  } else if (target.click) {
    target = await claimClick(target, direct);
    if (!target) return direct ? dashboard : null;
  }
  if (
    ![target.account, target.conversation].every(positiveId) ||
    !user.accounts?.some(
      account =>
        String(account.id) === target.account && account.status === 'active'
    )
  )
    return dashboard;
  return {
    name: 'inbox_conversation',
    params: { accountId: target.account, conversation_id: target.conversation },
    replace: true,
  };
};
