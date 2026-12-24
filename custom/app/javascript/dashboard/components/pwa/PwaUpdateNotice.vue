<script setup>
import { computed, inject } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import { PWA_UPDATES } from 'customDashboard/composables/usePwaUpdateGuard';

const props = defineProps({ settings: { type: Boolean, default: false } });
const update = inject(PWA_UPDATES, null);
const { t } = useI18n();
const prefix = 'PROFILE_SETTINGS.FORM.NOTIFICATIONS.PWA_UPDATE';
const visible = computed(
  () =>
    update &&
    (props.settings || (update.newer && !update.postponed && !update.blocked))
);
</script>

<template>
  <Transition>
    <section
      v-if="visible"
      class="flex shrink-0 flex-wrap items-center justify-between gap-2"
      :class="
        settings
          ? 'rounded-xl border border-n-weak p-4'
          : 'border-b border-n-weak bg-n-blue-2 px-3 py-2'
      "
      :aria-label="t(prefix + '.TITLE')"
    >
      <div class="min-w-0 text-body-small text-n-slate-11" role="status">
        <p v-if="settings" class="m-0 text-n-slate-12">
          {{
            update.current
              ? t(prefix + '.CURRENT', { version: update.current })
              : t(prefix + '.UNKNOWN')
          }}
          <span v-if="update.build" class="font-mono text-n-slate-11">
            · {{ update.build }}
          </span>
        </p>
        <p v-if="update.newer" class="m-0 font-medium text-n-slate-12">
          {{ t(prefix + '.AVAILABLE', { version: update.available }) }}
        </p>
        <p v-else-if="update.failed" class="m-0">{{ t(prefix + '.ERROR') }}</p>
        <p v-else-if="update.available" class="m-0">
          {{ t(prefix + '.SERVER', { version: update.available }) }}
        </p>
        <p v-if="update.newer && update.blocked" class="m-0">
          {{ t(prefix + '.BUSY') }}
        </p>
      </div>
      <div class="flex flex-wrap items-center gap-2 ms-auto">
        <Button
          v-if="!settings"
          sm
          ghost
          slate
          :label="t(prefix + '.LATER')"
          :disabled="update.checking"
          @click="update.postpone"
        />
        <Button
          v-if="update.newer"
          sm
          :label="t(prefix + '.APPLY')"
          :is-loading="update.checking"
          :disabled="update.blocked || update.checking"
          @click="update.apply"
        />
        <Button
          v-else-if="settings && update.current"
          sm
          slate
          faded
          :label="t(prefix + '.CHECK')"
          :is-loading="update.checking"
          @click="update.check"
        />
      </div>
    </section>
  </Transition>
</template>
