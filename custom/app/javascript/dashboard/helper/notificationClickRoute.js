const storageKey = 'chatwoot:notification-login-target';
const loginWindowMs = 10 * 60 * 1000;
const positiveId = value =>
  typeof value === 'string' && /^[1-9]\d*$/.test(value);

const takeLoginTarget = () => {
  try {
    const raw = sessionStorage.getItem(storageKey);
    if (raw) sessionStorage.removeItem(storageKey);
    return JSON.parse(raw);
  } catch {
    return null;
  }
};

// The handoff carries only identifiers. The resolved route still runs the dashboard guards.
export const notificationClickRoute = (to, loggedIn, user) => {
  if (to.query?.notification_intent) {
    takeLoginTarget();
    return null;
  }
  const recipient = to.query?.notification_recipient;
  let target;
  if (to.name === 'inbox_conversation' && recipient !== undefined) {
    target = {
      recipient,
      account: to.params.accountId,
      conversation: to.params.conversation_id,
    };
    takeLoginTarget();
    if (!loggedIn) {
      try {
        sessionStorage.setItem(
          storageKey,
          JSON.stringify({ ...target, expires: Date.now() + loginWindowMs })
        );
      } catch {
        // Login still proceeds when tab storage is unavailable.
      }
      return null;
    }
  } else if (loggedIn) {
    target = takeLoginTarget();
    if (
      !target ||
      !(target.expires > Date.now()) ||
      (to.name && to.name !== 'home')
    )
      return null;
  } else {
    return null;
  }
  if (
    ![target.recipient, target.account, target.conversation].every(
      positiveId
    ) ||
    String(user?.id) !== target.recipient ||
    !user.accounts?.some(
      account =>
        String(account.id) === target.account && account.status === 'active'
    )
  )
    return { path: '/app/', replace: true };
  return {
    name: 'inbox_conversation',
    params: { accountId: target.account, conversation_id: target.conversation },
    replace: true,
  };
};
