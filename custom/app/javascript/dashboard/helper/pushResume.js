import Cookies from 'js-cookie';
import {
  isPushSessionActive,
  isCurrentPushSession,
  pushSession,
  startPushSession,
} from './pushSession';
import {
  ensurePushSubscription,
  getPushEnvironment,
} from 'customDashboard/helper/pushHelper';

export const BROWSER_PUSH_SYNC_EVENT = 'chatwoot:browser-push-sync';
let observedPermission;
let pendingSync;
let permissionListener;

export const publishBrowserPushState = result => {
  window.dispatchEvent(
    new CustomEvent(BROWSER_PUSH_SYNC_EVENT, {
      detail: {
        status: result.status,
        permission: result.permission,
        reason: result.reason,
        cleanupError: Boolean(result.cleanupError),
        endpoint: result.subscription?.endpoint,
      },
    })
  );
};

export const syncBrowserPush = ({ reconnected = false } = {}) => {
  if (!isPushSessionActive()) return Promise.resolve();
  const session = pushSession();
  if (pendingSync && isCurrentPushSession(pendingSync.session)) {
    if (reconnected) pendingSync.reconnected = true;
    return pendingSync.promise;
  }
  const permission = getPushEnvironment().permission;
  // Local pop-up permission must not implicitly opt this device into Push.
  const recoverPermission =
    observedPermission?.permission === 'denied' &&
    isCurrentPushSession(observedPermission.session) &&
    permission === 'granted';
  // Keep a denied-to-granted transition until registration actually succeeds.
  if (!recoverPermission) observedPermission = { session, permission };
  const operation = { session, reconnected: false };
  pendingSync = operation;
  operation.promise = (async () => {
    let retryOnReconnect = false;
    try {
      const result = await ensurePushSubscription({ recoverPermission });
      if (
        pendingSync !== operation ||
        !isCurrentPushSession(session) ||
        getPushEnvironment().permission !== permission
      )
        return;
      observedPermission = { session, permission };
      publishBrowserPushState(result);
    } catch (error) {
      if (pendingSync !== operation || !isCurrentPushSession(session)) return;
      retryOnReconnect = operation.reconnected && !document.hidden;
      window.dispatchEvent(
        new CustomEvent(BROWSER_PUSH_SYNC_EVENT, {
          detail: {
            status: 'error',
            permission: getPushEnvironment().permission,
          },
        })
      );
      // eslint-disable-next-line no-console
      console.error('Push subscription synchronization failed');
    } finally {
      if (pendingSync === operation) {
        pendingSync = null;
        // A permission change during the worker check needs a fresh result.
        if (
          observedPermission &&
          isCurrentPushSession(session) &&
          (getPushEnvironment().permission !== permission || retryOnReconnect)
        ) {
          syncBrowserPush();
        }
      }
    }
  })();
  return operation.promise;
};
const syncWhenVisible = event => {
  if (!document.hidden && Cookies.get('cw_d_session_info'))
    syncBrowserPush({ reconnected: event.type === 'online' });
};

export const startBrowserPushResumeSync = () => {
  startPushSession();
  observedPermission = {
    session: pushSession(),
    permission: getPushEnvironment().permission,
  };
  permissionListener?.abort();
  permissionListener = new AbortController();
  const { signal } = permissionListener;
  navigator.permissions?.query({ name: 'notifications' }).then(
    permission => {
      if (!signal.aborted)
        permission.addEventListener('change', syncWhenVisible, { signal });
    },
    () => {
      // Browsers without a notifications descriptor use the focus and visibility listeners below.
    }
  );
  document.addEventListener('visibilitychange', syncWhenVisible);
  window.addEventListener('focus', syncWhenVisible);
  window.addEventListener('online', syncWhenVisible);
};

export const stopBrowserPushResumeSync = () => {
  observedPermission = null;
  pendingSync = null;
  permissionListener?.abort();
  permissionListener = null;
  document.removeEventListener('visibilitychange', syncWhenVisible);
  window.removeEventListener('focus', syncWhenVisible);
  window.removeEventListener('online', syncWhenVisible);
};
