import Cookies from 'js-cookie';

const key = 'chatwoot:pending-push-test:v1';
const lifetime = 10 * 60 * 1000;

const currentOwner = () => {
  const { uid, client } = JSON.parse(Cookies.get('cw_d_session_info') || '{}');
  return uid && client ? JSON.stringify([uid, client]) : null;
};

export const restorePendingPushTest = () => {
  try {
    const record = JSON.parse(sessionStorage.getItem(key));
    if (!record) return null;
    if (
      record.owner &&
      record.owner === currentOwner() &&
      record.path === window.location.pathname &&
      typeof record.id === 'string' &&
      record.expiresAt > Date.now()
    )
      return record;
    sessionStorage.removeItem(key);
  } catch {
    // Storage can be disabled. The open dialog still works in memory.
  }
  return null;
};

export const rememberPendingPushTest = () => {
  try {
    const owner = currentOwner();
    if (!owner) return null;
    const record = {
      id: crypto.randomUUID(),
      owner,
      path: window.location.pathname,
      expiresAt: Date.now() + lifetime,
    };
    sessionStorage.setItem(key, JSON.stringify(record));
    return record;
  } catch {
    return null;
  }
};

export const forgetPendingPushTest = id => {
  try {
    if (id && JSON.parse(sessionStorage.getItem(key))?.id === id)
      sessionStorage.removeItem(key);
  } catch {
    // An unavailable tab store cannot be restored on reload.
  }
};
