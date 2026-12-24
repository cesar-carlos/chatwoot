import { computed, provide, reactive, ref, shallowReactive, watch } from 'vue';
import {
  useDocumentVisibility,
  useEventListener,
  useIntervalFn,
  useSessionStorage,
} from '@vueuse/core';
import semver from 'semver';
import { useCallsStore } from 'dashboard/stores/calls';
import { isCallJoining } from 'dashboard/composables/useCallSession';
import { hasAnUpdateAvailable } from 'dashboard/components/app/versionCheckHelper';
import { isPwaStandalone } from '../helper/pushHelper';
import {
  getActiveInboxId,
  isOutboundInitiationActive,
} from './wavoip/useWavoipActiveCall';
import { PWA_UPDATES } from './usePwaUpdateGuard';
import buildVersion from '../../../../PWA_VERSION?raw';

const CHECK_INTERVAL = 15 * 60 * 1000;
const REMIND_AFTER = 4 * 60 * 60 * 1000;
const REQUEST_TIMEOUT = 10000;

const stableVersion = value =>
  typeof value === 'string' &&
  semver.valid(value) === value &&
  !semver.prerelease(value)
    ? value
    : null;

export function providePwaUpdates(
  userId,
  reload = () => window.location.reload()
) {
  if (!isPwaStandalone()) return;
  const current = stableVersion(buildVersion.trim());
  const build = window.globalConfig?.GIT_SHA?.slice(0, 7);
  const calls = useCallsStore();
  const guards = shallowReactive(new Set());
  const visibility = useDocumentVisibility();
  const available = ref(null);
  const checking = ref(false);
  const failed = ref(false);
  const now = ref(Date.now());
  const reminder = useSessionStorage(
    'chatwoot:pwa-reminder',
    {
      user: null,
      version: null,
      until: 0,
    },
    { flush: 'sync', writeDefaults: false }
  );
  const newer = computed(
    () => !!current && hasAnUpdateAvailable(available.value, current)
  );
  const postponed = computed(
    () =>
      reminder.value.user === userId() &&
      reminder.value.version === available.value &&
      reminder.value.until > now.value
  );
  const busy = () =>
    calls.hasActiveCall ||
    calls.hasIncomingCall ||
    isCallJoining() ||
    isOutboundInitiationActive() ||
    !!getActiveInboxId() ||
    Array.from(guards).some(guard => guard());

  let pending;
  const check = async () => {
    if (!userId() || !current || pending || visibility.value !== 'visible')
      return null;
    const request = new AbortController();
    pending = request;
    checking.value = true;
    const timeout = setTimeout(() => request.abort(), REQUEST_TIMEOUT);
    try {
      const response = await fetch('/pwa-version', {
        cache: 'no-store',
        credentials: 'omit',
        redirect: 'error',
        signal: request.signal,
      });
      const version =
        response.ok && stableVersion((await response.json()).version);
      if (pending !== request) return null;
      available.value = version || null;
      failed.value = !version;
      return version;
    } catch {
      if (pending === request) {
        available.value = null;
        failed.value = true;
      }
      return null;
    } finally {
      clearTimeout(timeout);
      if (pending === request) {
        now.value = Date.now();
        checking.value = false;
        pending = null;
      }
    }
  };

  const postpone = () => {
    reminder.value = {
      user: userId(),
      version: available.value,
      until: Date.now() + REMIND_AFTER,
    };
  };

  const apply = async () => {
    if (!newer.value || busy() || checking.value) return;
    const target = available.value;
    // A call, draft, rollback or different release can arrive during the request.
    if ((await check()) !== target || visibility.value !== 'visible' || busy())
      return;
    postpone();
    reload();
  };

  watch(
    userId,
    (_, __, onCleanup) => {
      available.value = null;
      failed.value = false;
      check();
      onCleanup(() => {
        pending?.abort();
        pending = null;
        checking.value = false;
      });
    },
    { immediate: true }
  );
  watch(visibility, check);
  useEventListener(window, ['online', 'pageshow'], check);
  useIntervalFn(check, CHECK_INTERVAL);

  provide(
    PWA_UPDATES,
    reactive({
      current,
      build,
      available,
      newer,
      postponed,
      guards,
      blocked: computed(busy),
      checking,
      failed,
      apply,
      postpone,
      check,
    })
  );
}
