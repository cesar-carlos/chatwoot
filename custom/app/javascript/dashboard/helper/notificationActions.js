/* global axios */
import { watch } from 'vue';
import authAPI from 'dashboard/api/auth';
import types from 'dashboard/store/mutation-types';
import { useAlert } from 'dashboard/composables';
import {
  setPopupRouteResolver,
  closePopupNotification,
  POPUP_DELIVERY_ERROR_EVENT,
} from 'customDashboard/composables/usePopupNotifications';

export const consumeNotificationIntent = async nonce => {
  const registration = await navigator.serviceWorker?.getRegistration('/sw.js');
  if (!registration?.active)
    throw new Error('Notification worker is unavailable');
  return new Promise((resolve, reject) => {
    const channel = new MessageChannel();
    const timeout = setTimeout(() => {
      channel.port1.close();
      reject(new Error('Notification action timed out'));
    }, 10000);
    channel.port1.onmessage = event => {
      clearTimeout(timeout);
      channel.port1.close();
      resolve(event.data);
    };
    registration.active.postMessage(
      { type: 'consume-notification-intent', nonce },
      [channel.port2]
    );
  });
};

export const executeNotificationRead = async (intent, store) => {
  const user = store.getters.getCurrentUser;
  if (!user?.id || String(user.id) !== String(intent?.user_id))
    throw new Error('Notification recipient does not match this session');
  if (
    !['account_id', 'notification_id'].every(key =>
      /^[1-9]\d*$/.test(String(intent[key]))
    )
  )
    throw new Error('Invalid notification action');
  const { data } = await axios.post(
    `/api/v1/accounts/${intent.account_id}/notification_actions/${intent.notification_id}/read`,
    {},
    { timeout: 10000 }
  );
  // Do not apply an old request's result to another user's session.
  if (String(store.getters.getCurrentUser?.id) !== String(user.id))
    return undefined;
  closePopupNotification(data.account_id, data.id);
  if (String(store.getters.getCurrentAccountId) === String(data.account_id)) {
    if (store.getters['notifications/getNotificationById'](data.id).id) {
      store.commit(`notifications/${types.READ_NOTIFICATION}`, {
        id: data.id,
        read_at: data.read_at,
      });
    }
    await store.dispatch('notifications/unReadCount');
  }
  return data;
};

export const startNotificationActions = (router, store, t) => {
  setPopupRouteResolver(() => router.currentRoute.value);
  const pendingReads = new Set();
  let active = true;
  let reads = Promise.resolve();
  const reportWindowContext = async event => {
    if (event.data?.type !== 'notification-window-context') return;
    const port = event.ports[0];
    const path = window.location.pathname;
    const userId = store.getters.getCurrentUser?.id;
    // Focusing an exact match bypasses the router's normal session validation.
    if (event.data.conversationPath === path && userId) {
      try {
        const { data } = await authAPI.validityCheck();
        const session = data.payload.data;
        const currentClient = authAPI.getAuthData()?.client;
        const accountId = router.currentRoute.value.params.accountId;
        if (
          !currentClient ||
          currentClient !== axios.defaults.headers.common.client ||
          String(session.id) !== String(userId) ||
          !session.accounts?.some(
            account =>
              String(account.id) === String(accountId) &&
              account.status === 'active'
          )
        ) {
          port?.postMessage(null);
          return;
        }
      } catch {
        port?.postMessage(null);
        return;
      }
    }
    // Navigation could interrupt a read, or the user may have switched while we waited.
    const available =
      active &&
      !pendingReads.size &&
      !router.currentRoute.value.query.notification_intent &&
      path === window.location.pathname &&
      userId === store.getters.getCurrentUser?.id;
    port?.postMessage(
      available
        ? {
            path,
            userId,
            ...(event.data.conversationPath === path && { verified: true }),
          }
        : null
    );
  };
  navigator.serviceWorker?.addEventListener('message', reportWindowContext);
  let deliveryErrorShown = false;
  const reportDeliveryError = () => {
    if (deliveryErrorShown) return;
    deliveryErrorShown = true;
    useAlert(t('PROFILE_SETTINGS.FORM.NOTIFICATIONS.POPUP_DELIVERY_ERROR'));
  };
  window.addEventListener(POPUP_DELIVERY_ERROR_EVENT, reportDeliveryError);
  const stop = watch(
    () => [
      router.currentRoute.value.query.notification_intent,
      store.getters.getCurrentUser?.id,
      store.getters.getAuthUIFlags?.isFetching,
    ],
    async ([nonce, userId, fetching]) => {
      if (!nonce || pendingReads.has(nonce) || fetching) return;
      pendingReads.add(nonce);
      const sameSession = () =>
        active && store.getters.getCurrentUser?.id === userId;
      try {
        await router.replace({
          query: {
            ...router.currentRoute.value.query,
            notification_intent: undefined,
          },
        });
        const intent = await consumeNotificationIntent(nonce);
        // Always consume the intent, including when login is required. Never
        // persist it for automatic execution after a subsequent login.
        if (!sameSession()) return;
        if (!userId) {
          useAlert(
            t('PROFILE_SETTINGS.FORM.NOTIFICATIONS.ACTION_LOGIN_REQUIRED')
          );
          await router.push({ name: 'login' });
          return;
        }
        if (!intent) throw new Error('Notification action expired');
        const read = () => {
          if (sameSession()) return executeNotificationRead(intent, store);
          return undefined;
        };
        reads = reads.then(read, read);
        await reads;
      } catch (error) {
        if (sameSession())
          useAlert(t('PROFILE_SETTINGS.FORM.NOTIFICATIONS.ACTION_READ_ERROR'));
      } finally {
        pendingReads.delete(nonce);
      }
    },
    { immediate: true, flush: 'sync' }
  );
  return () => {
    active = false;
    stop();
    navigator.serviceWorker?.removeEventListener(
      'message',
      reportWindowContext
    );
    window.removeEventListener(POPUP_DELIVERY_ERROR_EVENT, reportDeliveryError);
    setPopupRouteResolver(() => null);
  };
};
