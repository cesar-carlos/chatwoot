import Cookies from 'js-cookie';
import { requestNotificationPermission } from './notificationPermission';
import {
  destroyBrowserSubscription,
  synchronizeBrowserSubscription,
} from 'customDashboard/api/notificationSubscription';
import {
  assertPushSession,
  pushSession,
  beginPushLogout,
  pushRequest,
  PUSH_OPERATION_TIMEOUT_MS,
} from './pushSession';
import { waitForActiveWorker } from './serviceWorker';

export const PUSH_STATUS = {
  UNSUPPORTED: 'unsupported',
  REQUIRES_INSTALL: 'requires_install',
  DEFAULT: 'default',
  DENIED: 'denied',
  SUBSCRIBED: 'subscribed',
  UNSUBSCRIBED: 'unsubscribed',
};

export const LEGACY_PUSH_ENABLED_KEY = 'chatwoot_push_enabled';
export const PUSH_VAPID_STORAGE_KEY = 'chatwoot:push-vapid:v1';

export const pushPreferenceStorageKey = uid =>
  `chatwoot:push-enabled:v1:${uid}`;

// The session cookie already exposes uid to this origin. Keep it only in
// this device's localStorage and never send it to logs or the server.
export const currentPushUid = () => {
  const raw = Cookies.get('cw_d_session_info');
  if (!raw) return null;
  try {
    const uid = JSON.parse(raw)?.uid;
    return typeof uid === 'string' && uid !== '' ? uid : null;
  } catch {
    return null;
  }
};

export const readPushPreference = () => {
  const uid = currentPushUid();
  if (!uid) return null;
  const preference = localStorage.getItem(pushPreferenceStorageKey(uid));
  if (preference !== null) return preference;
  // A legacy "false" mixed logout with an explicit opt-out, so only an old
  // opt-in still applies. A missing uid is treated as no preference.
  return localStorage.getItem(LEGACY_PUSH_ENABLED_KEY) === 'true'
    ? 'true'
    : null;
};

const writePushPreference = value => {
  const uid = currentPushUid();
  if (!uid) return;
  localStorage.setItem(pushPreferenceStorageKey(uid), value);
};

export const isPushOptedOut = () => readPushPreference() === 'false';
let pendingOperation = Promise.resolve();

const enqueueOperation = operation => {
  const session = pushSession();
  const run = () => {
    assertPushSession(session);
    return operation(session);
  };
  const result = pendingOperation.then(run, run);
  pendingOperation = result.catch(() => {});
  return result;
};

const isIosDevice = () =>
  /iPad|iPhone|iPod/.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

export const isPwaStandalone = () =>
  window.matchMedia('(display-mode: standalone)').matches ||
  navigator.standalone === true;

export const getPushEnvironment = () => {
  const permission =
    'Notification' in window ? Notification.permission : PUSH_STATUS.DEFAULT;

  if (!window.isSecureContext) {
    return {
      supported: false,
      status: PUSH_STATUS.UNSUPPORTED,
      permission,
      reason: 'insecure_context',
    };
  }

  if (isIosDevice() && !isPwaStandalone()) {
    return {
      supported: false,
      status: PUSH_STATUS.REQUIRES_INSTALL,
      permission,
    };
  }

  const browserSupported =
    'serviceWorker' in navigator &&
    'PushManager' in window &&
    'Notification' in window;

  if (!browserSupported) {
    return {
      supported: false,
      status: PUSH_STATUS.UNSUPPORTED,
      permission,
      reason: 'unsupported_browser',
    };
  }
  if (!window.chatwootConfig?.vapidPublicKey) {
    return {
      supported: false,
      status: PUSH_STATUS.UNSUPPORTED,
      permission,
      reason: 'missing_configuration',
    };
  }

  return {
    supported: true,
    status: permission,
    permission,
  };
};

const registerServiceWorker = () =>
  waitForActiveWorker(
    navigator.serviceWorker.register('/sw.js', { updateViaCache: 'none' })
  );

const currentApplicationServerKey = () => {
  const key = window.chatwootConfig.vapidPublicKey;
  if (typeof key !== 'string') return new Uint8Array(key);

  const padding = '='.repeat((4 - (key.length % 4)) % 4);
  const base64 = (key + padding).replace(/-/g, '+').replace(/_/g, '/');
  return Uint8Array.from(atob(base64), character => character.charCodeAt(0));
};

const generateKeys = value =>
  btoa(String.fromCharCode.apply(null, new Uint8Array(value)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

const publicKeyToken = key => {
  if (typeof key === 'string' && key !== '') return key;
  if (ArrayBuffer.isView(key)) return generateKeys(key);
  return null;
};

const rememberSubscribedVapidKey = () => {
  const token = publicKeyToken(window.chatwootConfig?.vapidPublicKey);
  if (token) localStorage.setItem(PUSH_VAPID_STORAGE_KEY, token);
};

const subscriptionUsesCurrentKey = subscription => {
  const subscriptionKey = subscription.options?.applicationServerKey;
  if (!subscriptionKey) {
    const stored = localStorage.getItem(PUSH_VAPID_STORAGE_KEY);
    if (!stored) return true;
    return stored === publicKeyToken(window.chatwootConfig?.vapidPublicKey);
  }

  const actual = new Uint8Array(subscriptionKey);
  const expected = currentApplicationServerKey();
  return (
    actual.length === expected.length &&
    actual.every((value, index) => value === expected[index])
  );
};

export const getPushSubscriptionPayload = subscription => ({
  subscription_type: 'browser_push',
  subscription_attributes: {
    endpoint: subscription.endpoint,
    p256dh: generateKeys(subscription.getKey('p256dh')),
    auth: generateKeys(subscription.getKey('auth')),
  },
});

export const sendRegistrationToServer = async (
  subscription,
  session = pushSession()
) => {
  assertPushSession(session);
  if (!Cookies.get('cw_d_session_info')) {
    throw new Error(
      'Cannot synchronize a push subscription without authentication'
    );
  }

  return synchronizeBrowserSubscription(
    getPushSubscriptionPayload(subscription)
  );
};

const subscribe = registration =>
  registration.pushManager.subscribe({
    userVisibleOnly: true,
    applicationServerKey: currentApplicationServerKey(),
  });

const synchronizePushSubscription = async (
  environment,
  serviceWorkerRegistration,
  currentSubscription,
  session
) => {
  const registration =
    serviceWorkerRegistration || (await registerServiceWorker());
  let subscription =
    currentSubscription ?? (await registration.pushManager.getSubscription());
  let cleanupError;
  assertPushSession(session);

  if (subscription && !subscriptionUsesCurrentKey(subscription)) {
    try {
      await pushRequest(options =>
        destroyBrowserSubscription(subscription.endpoint, options)
      );
    } catch (error) {
      cleanupError = error;
    }

    assertPushSession(session);
    const removed = await subscription.unsubscribe();
    if (!removed) {
      throw new Error('The browser did not remove the stale push subscription');
    }
    subscription = null;
  }

  assertPushSession(session);
  if (!subscription) {
    subscription = await subscribe(registration);
    try {
      assertPushSession(session);
    } catch (error) {
      await subscription.unsubscribe();
      throw error;
    }
  }
  rememberSubscribedVapidKey();
  await sendRegistrationToServer(subscription, session);
  assertPushSession(session);

  return {
    ...environment,
    status: PUSH_STATUS.SUBSCRIBED,
    subscription,
    cleanupError,
  };
};

const ensurePushSubscriptionOperation = async (session, recoverPermission) => {
  const environment = getPushEnvironment();
  if (!environment.supported || environment.permission !== 'granted') {
    return environment;
  }

  const pushPreference = readPushPreference();
  if (pushPreference === 'false') {
    return { ...environment, status: PUSH_STATUS.UNSUBSCRIBED };
  }

  const registration = await registerServiceWorker();
  const subscription = await registration.pushManager.getSubscription();
  assertPushSession(session);
  if (pushPreference === null && !subscription && !recoverPermission) {
    return { ...environment, status: PUSH_STATUS.UNSUBSCRIBED };
  }

  const result = await synchronizePushSubscription(
    environment,
    registration,
    subscription,
    session
  );
  assertPushSession(session);
  writePushPreference('true');
  return result;
};

export const ensurePushSubscription = ({ recoverPermission = false } = {}) =>
  enqueueOperation(session =>
    ensurePushSubscriptionOperation(session, recoverPermission)
  );

const requestAndSubscribeOperation = async (
  session,
  environment,
  permissionRequest
) => {
  if (!environment.supported) return environment;

  const permission = await permissionRequest;

  if (permission !== 'granted') {
    return { ...environment, status: permission, permission };
  }

  assertPushSession(session);
  const result = await synchronizePushSubscription(
    {
      ...environment,
      status: permission,
      permission,
    },
    null,
    null,
    session
  );
  assertPushSession(session);
  writePushPreference('true');
  return result;
};

export const requestAndSubscribe = () => {
  pushSession();
  const environment = getPushEnvironment();
  // Start the permission prompt during the click, not after a queued sync.
  const permission = environment.supported
    ? requestNotificationPermission()
    : Promise.resolve(environment.permission);
  return enqueueOperation(session =>
    requestAndSubscribeOperation(session, environment, permission)
  );
};

const unsubscribePushOperation = async session => {
  const environment = getPushEnvironment();
  if (!('serviceWorker' in navigator)) {
    writePushPreference('false');
    return { ...environment, status: PUSH_STATUS.UNSUBSCRIBED };
  }

  const registration = await navigator.serviceWorker.getRegistration('/sw.js');
  const subscription = await registration?.pushManager.getSubscription();
  assertPushSession(session);
  if (!subscription) {
    writePushPreference('false');
    return { ...environment, status: PUSH_STATUS.UNSUBSCRIBED };
  }

  let serverError;
  try {
    await pushRequest(options =>
      destroyBrowserSubscription(subscription.endpoint, options)
    );
  } catch (error) {
    serverError = error;
  }

  assertPushSession(session);
  const removedLocally = await subscription.unsubscribe();
  if (!removedLocally) {
    throw new Error('The browser did not remove the push subscription');
  }
  assertPushSession(session);
  writePushPreference('false');
  return {
    ...environment,
    status: PUSH_STATUS.UNSUBSCRIBED,
    serverError,
  };
};

export const unsubscribePush = () => enqueueOperation(unsubscribePushOperation);

// Logout bypasses the synchronization queue and cancels its network requests.
export const cleanupPushOnLogout = async () => {
  beginPushLogout();
  pendingOperation = Promise.resolve();
  // Logout removes this device's subscription but must not record an opt-out:
  // only an explicit "disable" does. Otherwise the next login (for example
  // after reinstalling the app) would never resubscribe or show the invitation.
  const controller = new AbortController();
  let timeout;
  const cleanup = (async () => {
    if (!('serviceWorker' in navigator)) return {};
    const registration =
      await navigator.serviceWorker.getRegistration('/sw.js');
    if (controller.signal.aborted) return {};
    const subscription = await registration?.pushManager.getSubscription();
    if (!subscription || controller.signal.aborted) return {};
    // Attempt local cancellation even if remote deletion never completes.
    const results = await Promise.allSettled([
      subscription.unsubscribe(),
      destroyBrowserSubscription(subscription.endpoint, {
        signal: controller.signal,
      }),
    ]);
    return {
      serverError: results.find(result => result.status === 'rejected'),
    };
  })();
  try {
    return await Promise.race([
      cleanup,
      new Promise((resolve, reject) => {
        timeout = setTimeout(() => {
          controller.abort();
          reject(new Error('Push logout cleanup timed out'));
        }, PUSH_OPERATION_TIMEOUT_MS);
      }),
    ]);
  } finally {
    clearTimeout(timeout);
    controller.abort();
  }
};
