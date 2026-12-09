<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { useBranding } from 'shared/composables/useBranding';
import Button from 'dashboard/components-next/button/Button.vue';
import { getPushPermissionHelpPlatform } from 'customDashboard/helper/pushPermissionHelp';

defineProps({
  busy: { type: Boolean, default: false },
  permissionDenied: { type: Boolean, default: true },
});
const emit = defineEmits(['recheck']);
const { t } = useI18n();
const { replaceInstallationName } = useBranding();
const prefix = 'PROFILE_SETTINGS.FORM.NOTIFICATIONS.';
const platform = getPushPermissionHelpPlatform();
const site = window.location.origin;
const edgeSettingsAddress = 'edge://settings/content/notifications';
const copySettingsAddress = async () => {
  try {
    await copyTextToClipboard(edgeSettingsAddress);
    useAlert(t(`${prefix}PWA_ADDRESS_COPIED`));
  } catch {
    useAlert(t(`${prefix}PWA_COPY_ERROR`));
  }
};
const instruction = computed(() =>
  replaceInstallationName(t(`${prefix}PUSH_HELP_${platform}`))
);
</script>

<template>
  <div class="flex flex-col gap-3 text-body-small text-n-slate-11">
    <p class="m-0 select-text break-all">
      {{ t(`${prefix}PUSH_HELP_SITE`, { site }) }}
    </p>
    <p v-if="permissionDenied" class="m-0">{{ instruction }}</p>
    <p v-else class="m-0">{{ t(`${prefix}PUSH_BANNER_HELP_${platform}`) }}</p>
    <div
      v-if="permissionDenied && platform === 'EDGE'"
      class="flex flex-wrap items-center gap-2"
    >
      <code class="select-all break-all">{{ edgeSettingsAddress }}</code>
      <Button
        sm
        ghost
        :label="t(`${prefix}PUSH_COPY_SETTINGS_ADDRESS`)"
        @click="copySettingsAddress"
      />
    </div>
    <p v-if="permissionDenied" class="m-0">
      {{ t(`${prefix}PUSH_HELP_SYSTEM`) }}
    </p>
    <Button
      v-if="permissionDenied"
      :label="t(`${prefix}PUSH_RECHECK_ACTION`)"
      :disabled="busy"
      :is-loading="busy"
      @click="emit('recheck')"
    />
  </div>
</template>
