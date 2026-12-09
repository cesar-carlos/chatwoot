import { PUSH_OPERATION_TIMEOUT_MS } from './pushSession';

const activePushTestStatus = async testTag => {
  const registration = await navigator.serviceWorker.getRegistration('/sw.js');
  if (!registration) return 'missing';
  if (!registration.getNotifications) return 'display_unknown';
  // Some browsers ignore Notification.tag; the worker also stores the ID in data.
  const notices = await registration.getNotifications();
  const notice = notices.find(
    item => item.data?.testTag === testTag || item.tag === testTag
  );
  if (notice) return notice.data?.fallback ? 'listed_fallback' : 'listed';
  return (await registration.pushManager.getSubscription())
    ? 'not_listed'
    : 'missing';
};

export const inspectActivePushTest = async testTag => {
  if (!testTag) return 'display_unknown';
  let timer;
  try {
    const timeout = new Promise(resolve => {
      timer = setTimeout(
        () => resolve('display_unknown'),
        PUSH_OPERATION_TIMEOUT_MS
      );
    });
    return await Promise.race([activePushTestStatus(testTag), timeout]);
  } catch {
    // Access to the notification list varies by OS, even with permission.
    return 'display_unknown';
  } finally {
    clearTimeout(timer);
  }
};

export const classifyPushDiagnosticError = error => {
  const status = error.response?.status;
  const reasons = {
    401: 'session',
    403: 'session',
    404: 'missing',
    409: 'processing',
    422: 'invalid',
    429: 'limited',
    502: 'delivery',
  };
  if (reasons[status]) return { kind: reasons[status] };
  if (
    [
      'ECONNABORTED',
      'ETIMEDOUT',
      'ERR_CANCELED',
      'PUSH_WORKER_TIMEOUT',
    ].includes(error.code)
  )
    return { kind: 'timeout' };
  return { kind: 'connection' };
};
