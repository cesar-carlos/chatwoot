import Cookies from 'js-cookie';

const key = 'chatwoot:pending-push-test:v1';
const accountPrefix = `${key}:account:`;
const keyFor = accountId => (accountId ? `${accountPrefix}${accountId}` : key);
const lifetime = 10 * 60 * 1000;

const currentOwner = () => {
  const { uid, client } = JSON.parse(Cookies.get('cw_d_session_info') || '{}');
  return uid && client ? JSON.stringify([uid, client]) : null;
};

const storeFor = accountId => (accountId ? localStorage : sessionStorage);

const readPendingTest = (accountId, storageKey = keyFor(accountId)) => {
  try {
    const storage = storeFor(accountId);
    const record = JSON.parse(storage.getItem(storageKey));
    if (!record) return null;
    if (
      !record.owner ||
      record.owner !== currentOwner() ||
      typeof record.id !== 'string' ||
      !(record.expiresAt > Date.now())
    ) {
      storage.removeItem(storageKey);
      return null;
    }
    // A different account may be displayed briefly while the dashboard starts.
    if (accountId)
      return record.accountId === String(accountId) ? record : null;
    if (record.path === window.location.pathname) return record;
    storage.removeItem(storageKey);
  } catch {
    // Storage can be disabled. The open dialog still works in memory.
  }
  return null;
};

export const restoreInstalledPushTest = accountId => {
  if (!accountId) return null;
  // Older installed versions kept one pending request for all accounts.
  return readPendingTest(accountId) || readPendingTest(accountId, key);
};

export const restorePendingPushTest = accountId =>
  restoreInstalledPushTest(accountId) || readPendingTest(null);

export const rememberPendingPushTest = accountId => {
  try {
    const owner = currentOwner();
    if (!owner) return null;
    const existing = restoreInstalledPushTest(accountId);
    if (existing) return existing;
    const scope = accountId
      ? { accountId: String(accountId) }
      : { path: window.location.pathname };
    const record = {
      id: crypto.randomUUID(),
      owner,
      ...scope,
      expiresAt: Date.now() + lifetime,
    };
    storeFor(accountId).setItem(keyFor(accountId), JSON.stringify(record));
    return record;
  } catch {
    return null;
  }
};

export const clearPendingPushTestsOnLogout = () => {
  ['localStorage', 'sessionStorage'].forEach(name => {
    try {
      const storage = window[name];
      Object.keys(storage).forEach(storageKey => {
        if (storageKey === key || storageKey.startsWith(accountPrefix))
          storage.removeItem(storageKey);
      });
    } catch {
      // Each store can be unavailable independently during logout.
    }
  });
};

export const forgetPendingPushTest = record => {
  if (!record) return;
  try {
    const storage = storeFor(record.accountId);
    const storageKeys = record.accountId
      ? [keyFor(record.accountId), key]
      : [key];
    storageKeys.forEach(storageKey => {
      if (JSON.parse(storage.getItem(storageKey))?.id === record.id)
        storage.removeItem(storageKey);
    });
  } catch {
    // Storage may have become unavailable since the test was requested.
  }
};
