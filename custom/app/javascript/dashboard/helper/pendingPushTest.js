import Cookies from 'js-cookie';

const key = 'chatwoot:pending-push-test:v1';
const lifetime = 10 * 60 * 1000;

const currentOwner = () => {
  const { uid, client } = JSON.parse(Cookies.get('cw_d_session_info') || '{}');
  return uid && client ? JSON.stringify([uid, client]) : null;
};

const storeFor = accountId => (accountId ? localStorage : sessionStorage);

const readPendingTest = accountId => {
  try {
    const storage = storeFor(accountId);
    const record = JSON.parse(storage.getItem(key));
    if (!record) return null;
    if (
      !record.owner ||
      record.owner !== currentOwner() ||
      typeof record.id !== 'string' ||
      !(record.expiresAt > Date.now())
    ) {
      storage.removeItem(key);
      return null;
    }
    // A different account may be displayed briefly while the dashboard starts.
    if (accountId)
      return record.accountId === String(accountId) ? record : null;
    if (record.path === window.location.pathname) return record;
    storage.removeItem(key);
  } catch {
    // Storage can be disabled. The open dialog still works in memory.
  }
  return null;
};

export const restoreInstalledPushTest = accountId =>
  accountId ? readPendingTest(accountId) : null;

export const restorePendingPushTest = accountId =>
  restoreInstalledPushTest(accountId) || readPendingTest(null);

export const rememberPendingPushTest = accountId => {
  try {
    const owner = currentOwner();
    if (!owner) return null;
    const scope = accountId
      ? { accountId: String(accountId) }
      : { path: window.location.pathname };
    const record = {
      id: crypto.randomUUID(),
      owner,
      ...scope,
      expiresAt: Date.now() + lifetime,
    };
    storeFor(accountId).setItem(key, JSON.stringify(record));
    return record;
  } catch {
    return null;
  }
};

export const clearPendingPushTestsOnLogout = () => {
  ['localStorage', 'sessionStorage'].forEach(name => {
    try {
      window[name].removeItem(key);
    } catch {
      // Each store can be unavailable independently during logout.
    }
  });
};

export const forgetPendingPushTest = record => {
  if (!record) return;
  try {
    const storage = storeFor(record.accountId);
    if (JSON.parse(storage.getItem(key))?.id === record.id)
      storage.removeItem(key);
  } catch {
    // Storage may have become unavailable since the test was requested.
  }
};
