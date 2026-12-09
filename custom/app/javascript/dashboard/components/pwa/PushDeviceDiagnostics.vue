<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useDocumentVisibility } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import {
  forgetPendingPushTest,
  rememberPendingPushTest,
  restorePendingPushTest,
  restoreInstalledPushTest,
} from 'customDashboard/helper/pendingPushTest';
import { isPwaStandalone } from 'customDashboard/helper/pushHelper';
import PushPermissionHelp from './PushPermissionHelp.vue';
import PwaInstallationHelp from './PwaInstallationHelp.vue';

const props = defineProps({
  device: { type: Object, required: true },
  accountId: { type: [String, Number], default: null },
});
const installedAccount = computed(() =>
  props.accountId && isPwaStandalone() ? props.accountId : null
);
const { t } = useI18n();
const prefix = 'PROFILE_SETTINGS.FORM.NOTIFICATIONS.';
const dialog = ref(null);
const result = ref(null);
const awaitingPermission = ref(false);
const visibility = useDocumentVisibility();
let mounted = true;
let revision = 0;
let pendingTest = null;
const forget = () => {
  forgetPendingPushTest(pendingTest);
  pendingTest = null;
};
const busy = computed(() => props.device.disabled.value);
const activity = computed(() => props.device.activity.value);
const kind = computed(() => result.value?.kind);
// A permission decision can change while the diagnostic dialog remains open.
watch(
  () => props.device.status.value,
  status => {
    if (
      ['listed', 'listed_fallback', 'not_listed', 'display_unknown'].includes(
        kind.value
      )
    ) {
      if (status === 'denied' || status === 'default')
        result.value = { kind: status };
      return;
    }
    if (
      status === 'checking' ||
      !['denied', 'default', 'ready', 'resuming', 'banner'].includes(kind.value)
    )
      return;
    if (kind.value === 'banner' && status === 'subscribed') return;
    result.value = {
      kind:
        status === 'subscribed' ? 'ready' : props.device.reason.value || status,
    };
  }
);
const display = value => {
  if (!mounted || !value) return;
  result.value = value;
  dialog.value.open();
};
const close = () => {
  forget();
  revision += 1;
  awaitingPermission.value = false;
  result.value = null;
};
const runTest = async recoverPermission => {
  if (busy.value) return;
  awaitingPermission.value = false;
  revision += 1;
  const currentRevision = revision;
  const canSend = () => mounted && currentRevision === revision;
  const validRequest = () =>
    !pendingTest ||
    restorePendingPushTest(installedAccount.value)?.id === pendingTest.id;
  let value = null;
  if (validRequest()) {
    value = await props.device.test({
      recoverPermission,
      canSend: () => canSend() && validRequest(),
      requestId: pendingTest?.id,
    });
  }
  if (!canSend()) return;
  if (!value && !validRequest()) {
    forget();
    display({ kind: 'expired' });
    return;
  }
  if (value) {
    awaitingPermission.value = value.awaitingPermission === true;
    if (awaitingPermission.value)
      pendingTest ??= rememberPendingPushTest(installedAccount.value);
    else forget();
    display(value);
  }
};
const test = () => runTest(false);
watch(
  () =>
    awaitingPermission.value &&
    visibility.value === 'visible' &&
    !busy.value &&
    props.device.permission.value === 'granted' &&
    ['subscribed', 'unsubscribed'].includes(props.device.status.value),
  ready => {
    if (ready) runTest(true);
  }
);
const inspect = async mode => {
  const currentRevision = revision;
  const testTag = result.value?.testTag ?? null;
  const options =
    mode === 'delivery'
      ? { testTag }
      : { recoverPermission: mode === 'recover' };
  const value = await props.device.inspect(options);
  if (mounted && currentRevision === revision && value)
    result.value = {
      ...value,
      testTag,
      kind: mode === 'banner' && value.kind === 'ready' ? 'banner' : value.kind,
    };
};
const activate = async () => {
  const currentRevision = revision;
  // Invoke without awaiting anything first: preserve the native permission gesture.
  const value = await props.device.activate();
  if (mounted && currentRevision === revision && value)
    result.value = {
      kind:
        value.status === 'subscribed' ? 'ready' : value.reason || value.status,
    };
};
const handleStorageChange = event => {
  if (
    awaitingPermission.value &&
    pendingTest?.accountId &&
    event.storageArea === window.localStorage &&
    restoreInstalledPushTest(installedAccount.value)?.id !== pendingTest.id
  )
    dialog.value?.close();
};
onMounted(() => {
  window.addEventListener('storage', handleStorageChange);
  pendingTest = restorePendingPushTest(installedAccount.value);
  if (!pendingTest) return;
  awaitingPermission.value = true;
  const permission = props.device.permission.value;
  display({ kind: permission === 'granted' ? 'resuming' : permission });
});
defineExpose({ test });
onUnmounted(() => {
  window.removeEventListener('storage', handleStorageChange);
  mounted = false;
  // The installed app can lose its entire window on the way back from Settings.
  if (!pendingTest?.accountId) forget();
});
</script>

<template>
  <Dialog
    ref="dialog"
    width="sm"
    overflow-y-auto
    :title="t(`${prefix}PUSH_TEST_ACTION`)"
    :show-confirm-button="false"
    :cancel-button-label="t(`${prefix}PUSH_DONE_ACTION`)"
    @close="close"
  >
    <div v-if="result" class="flex flex-col gap-3" aria-live="polite">
      <p
        v-if="busy && activity"
        class="m-0 text-body-small text-n-slate-11"
        role="status"
      >
        {{ t(`${prefix}PUSH_STATUS_${activity.toUpperCase()}`) }}
      </p>
      <p class="m-0 text-body-small text-n-slate-11">
        {{ t(`${prefix}PUSH_DIAGNOSTIC_${kind.toUpperCase()}`) }}
      </p>
      <p v-if="awaitingPermission" class="m-0 text-body-small text-n-slate-11">
        {{ t(`${prefix}PUSH_TEST_AWAITING_PERMISSION`) }}
      </p>
      <div v-if="kind === 'accepted'" class="flex flex-wrap gap-2">
        <Button
          ghost
          :label="t(`${prefix}PUSH_NO_BANNER_ACTION`)"
          :disabled="busy"
          @click="inspect('banner')"
        />
        <Button
          :label="t(`${prefix}PUSH_RECEIVED_ACTION`)"
          :disabled="busy"
          @click="dialog.close()"
        />
        <Button
          ghost
          :label="t(`${prefix}PUSH_NOT_RECEIVED_ACTION`)"
          :disabled="busy"
          @click="inspect('delivery')"
        />
      </div>
      <PushPermissionHelp
        v-if="['denied', 'banner', 'listed', 'listed_fallback'].includes(kind)"
        :permission-denied="kind === 'denied'"
        :busy="busy"
        @recheck="inspect('recover')"
      />
      <Button
        v-if="
          kind === 'not_listed' ||
          (kind === 'display_unknown' && result.testTag)
        "
        :label="t(`${prefix}PUSH_CHECK_SAME_TEST`)"
        :disabled="busy"
        @click="inspect('delivery')"
      />
      <PwaInstallationHelp v-if="kind === 'requires_install'" />
      <Button
        v-if="['default', 'opt_out', 'unsubscribed', 'error'].includes(kind)"
        :label="
          t(
            `${prefix}${kind === 'default' ? 'PUSH_ALLOW_ACTION' : 'PUSH_ACTIVATE_ACTION'}`
          )
        "
        :disabled="busy"
        :is-loading="busy"
        @click="activate"
      />
      <Button
        v-if="kind === 'missing'"
        :label="t(`${prefix}PUSH_RECOVER_ACTION`)"
        :disabled="busy"
        :is-loading="busy"
        @click="inspect('recover')"
      />
      <Button
        v-if="
          [
            'ready',
            'banner',
            'listed',
            'listed_fallback',
            'not_listed',
            'display_unknown',
            'expired',
            'invalid',
            'delivery',
            'connection',
            'timeout',
          ].includes(kind)
        "
        :label="t(`${prefix}PUSH_TEST_ACTION`)"
        :disabled="busy"
        :is-loading="busy"
        @click="test"
      />
    </div>
  </Dialog>
</template>
