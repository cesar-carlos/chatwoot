<script setup>
import { computed, ref, watch, onMounted, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useTimestamp } from '@vueuse/core';
import { useMapGetter } from 'dashboard/composables/store';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ImportContactLabel from 'customDashboard/components/ImportContactLabel.vue';
import { useContactLabelMaintenance } from 'customDashboard/composables/useContactLabelMaintenance';

const props = defineProps({
  accountId: { type: Number, required: true },
  selectedIds: { type: Array, default: () => [] },
  context: { type: Object, required: true },
});
const emit = defineEmits(['close', 'finished']);
const { t } = useI18n();
const currentUser = useMapGetter('getCurrentUser');
const dialog = ref(null);
const now = useTimestamp({ interval: 1000 });
const action = ref('add');
const scope = ref(props.selectedIds.length ? 'selected' : 'current');
const source = ref(null);
const destination = ref(null);
const sourceBusy = ref(false);
const destinationBusy = ref(false);
const manager = useContactLabelMaintenance(props.accountId, () =>
  emit('finished')
);
const { operation, history, historyLoading, busy, error } = manager;
const isOwner = computed(
  () => operation.value?.user_id === currentUser.value.id
);
const editable = computed(() => !operation.value);
const selection = computed(() => {
  if (scope.value === 'selected')
    return { mode: 'selected', ids: [...props.selectedIds] };
  if (scope.value === 'all') return { mode: 'all' };
  return props.context;
});
const canPrepare = computed(
  () =>
    !busy.value &&
    (action.value === 'add' || (source.value && !sourceBusy.value)) &&
    (action.value === 'remove' ||
      (destination.value && !destinationBusy.value)) &&
    (action.value !== 'replace' || source.value !== destination.value) &&
    (scope.value !== 'selected' || props.selectedIds.length) &&
    selection.value
);
watch([action, scope, source, destination], () => manager.invalidate());
const expired = computed(
  () =>
    operation.value?.expires_at &&
    Date.parse(operation.value.expires_at) <= now.value
);
const prepare = () => {
  if (!canPrepare.value) return;
  manager.prepare({
    operation: action.value,
    selection: selection.value,
    ...(action.value !== 'add' ? { source_label_id: source.value } : {}),
    ...(action.value !== 'remove'
      ? { destination_label_id: destination.value }
      : {}),
  });
};
const newReview = () => {
  manager.invalidate();
  manager.loadHistory();
};
const reviewAction = computed(() =>
  t(`LABEL_MAINTENANCE.ACTIONS.${operation.value?.operation || action.value}`)
);
watch(
  () => [props.context, props.selectedIds],
  () => {
    if (
      (busy.value && !operation.value) ||
      operation.value?.status === 'ready' ||
      operation.value?.status === 'preparing'
    )
      manager.invalidate();
  },
  { deep: true }
);
onMounted(async () => {
  await nextTick();
  dialog.value.open();
  manager.loadHistory();
});
</script>

<template>
  <Dialog
    ref="dialog"
    width="2xl"
    content-class="overflow-x-hidden [scrollbar-gutter:stable] dark:[color-scheme:dark] pe-3"
    overflow-y-auto
    :title="t('LABEL_MAINTENANCE.TITLE')"
    :show-confirm-button="false"
    :show-cancel-button="false"
    @close="emit('close')"
    @confirm="editable && prepare()"
  >
    <div class="flex min-w-0 flex-col gap-5 py-1 break-words">
      <p class="text-sm text-n-slate-11">{{ t('LABEL_MAINTENANCE.HELP') }}</p>
      <template v-if="editable">
        <fieldset class="flex flex-wrap gap-2">
          <legend class="mb-2 text-sm font-medium text-n-slate-12">
            {{ t('LABEL_MAINTENANCE.ACTION') }}
          </legend>
          <Button
            v-for="item in ['add', 'remove', 'replace']"
            :key="item"
            type="button"
            :variant="action === item ? 'solid' : 'faded'"
            :aria-pressed="action === item"
            :label="t(`LABEL_MAINTENANCE.ACTIONS.${item}`)"
            :disabled="busy"
            @click="action = item"
          />
        </fieldset>
        <div
          class="flex min-w-0 flex-col gap-5"
          :inert="busy ? '' : undefined"
          :aria-busy="busy"
        >
          <ImportContactLabel
            v-if="action !== 'add'"
            v-model="source"
            title-key="LABEL_MAINTENANCE.SOURCE"
            help-key=""
            :allow-create="false"
            @busy="sourceBusy = $event"
          />
          <ImportContactLabel
            v-if="action !== 'remove'"
            v-model="destination"
            title-key="LABEL_MAINTENANCE.DESTINATION"
            help-key=""
            @busy="destinationBusy = $event"
          />
        </div>
        <fieldset
          class="flex flex-col gap-2 text-sm text-n-slate-12"
          :disabled="busy"
        >
          <legend class="mb-2 font-medium">
            {{ t('LABEL_MAINTENANCE.SCOPE') }}
          </legend>
          <label
            v-for="item in ['selected', 'current', 'all']"
            :key="item"
            class="flex items-center gap-2"
          >
            <input
              v-model="scope"
              type="radio"
              name="contact-label-scope"
              :value="item"
              :disabled="
                (item === 'selected' && !selectedIds.length) ||
                (item === 'current' && !context)
              "
            />
            {{
              t(`LABEL_MAINTENANCE.SCOPES.${item}`, {
                count: selectedIds.length,
              })
            }}
          </label>
        </fieldset>
        <p v-if="scope === 'all'" class="text-sm text-n-amber-11">
          {{ t('LABEL_MAINTENANCE.ALL_WARNING') }}
        </p>
        <Button
          type="button"
          :label="t('LABEL_MAINTENANCE.REVIEW')"
          :disabled="!canPrepare"
          :is-loading="busy"
          @click="prepare"
        />
      </template>
      <section
        v-else
        class="flex flex-col gap-3 rounded-xl border border-n-weak p-4"
        aria-live="polite"
      >
        <h4 class="font-medium text-n-slate-12">{{ reviewAction }}</h4>
        <p class="text-sm text-n-slate-11">
          {{
            [
              operation.label_snapshot.source?.title,
              operation.label_snapshot.destination?.title,
            ]
              .filter(Boolean)
              .join(' → ')
          }}
        </p>
        <p class="text-sm text-n-slate-11">
          {{ t(`LABEL_MAINTENANCE.MODES.${operation.selection.mode}`) }}
        </p>
        <p class="font-medium text-n-slate-12">
          {{ t(`LABEL_MAINTENANCE.STATUS.${operation.status}`) }}
        </p>
        <p class="text-sm text-n-slate-11">
          {{
            t('LABEL_MAINTENANCE.TOTAL', {
              total: operation.total,
              count: operation.expected_changes,
            })
          }}
        </p>
        <div
          class="grid grid-cols-1 gap-2 text-sm text-n-slate-11 sm:grid-cols-2"
        >
          <div
            v-for="item in [
              'changed',
              'unchanged',
              'skipped',
              'failed',
              'pending',
            ]"
            :key="item"
          >
            {{
              t(`LABEL_MAINTENANCE.COUNTS.${item}`, {
                count: operation.counts[item] || 0,
              })
            }}
          </div>
        </div>
        <ul v-if="operation.failures?.length" class="text-sm text-n-ruby-11">
          <li v-for="[id, code] in operation.failures" :key="id">
            {{ t(`LABEL_MAINTENANCE.ERRORS.${code}`, { id }) }}
          </li>
        </ul>
        <p v-if="operation.selection.q" class="text-sm text-n-slate-11">
          {{
            t('LABEL_MAINTENANCE.SEARCH_TERM', { value: operation.selection.q })
          }}
        </p>
        <p
          v-if="operation.error_code"
          role="alert"
          class="text-sm text-n-ruby-11"
        >
          {{ t(`LABEL_MAINTENANCE.ERRORS.${operation.error_code}`) }}
        </p>
        <p v-if="operation.status === 'ready'" class="text-sm text-n-slate-11">
          {{ t('LABEL_MAINTENANCE.CONFIRM_HELP') }}
        </p>
        <Button
          v-if="operation.status === 'ready' && isOwner"
          type="button"
          :label="t('LABEL_MAINTENANCE.CONFIRM')"
          :disabled="busy || expired || !operation.total"
          @click="manager.confirm"
        />
        <p
          v-if="operation.status === 'ready' && expired"
          class="text-sm text-n-amber-11"
        >
          {{ t('LABEL_MAINTENANCE.STATUS.expired') }}
        </p>
        <Button
          v-if="operation.stalled && isOwner"
          type="button"
          :label="t('LABEL_MAINTENANCE.RESUME')"
          :disabled="busy"
          @click="manager.resume"
        />
        <Button
          type="button"
          variant="faded"
          :label="t('LABEL_MAINTENANCE.REFRESH')"
          :disabled="busy"
          @click="manager.refresh"
        />
        <Button
          type="button"
          variant="ghost"
          :label="t('LABEL_MAINTENANCE.NEW')"
          :disabled="busy"
          @click="newReview"
        />
      </section>
      <p v-if="error" role="alert" class="text-sm text-n-ruby-11">
        {{ error }}
      </p>
      <section
        v-if="editable"
        class="flex flex-col gap-2 border-t border-n-weak pt-4"
      >
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h4 class="font-medium text-n-slate-12">
            {{ t('LABEL_MAINTENANCE.HISTORY') }}
          </h4>
          <Button
            type="button"
            variant="ghost"
            size="sm"
            :label="t('LABEL_MAINTENANCE.REFRESH')"
            :disabled="historyLoading"
            :is-loading="historyLoading"
            @click="manager.loadHistory"
          />
        </div>
        <p
          v-if="!historyLoading && !error && !history.length"
          class="text-sm text-n-slate-11"
          role="status"
        >
          {{ t('LABEL_MAINTENANCE.HISTORY_EMPTY') }}
        </p>
        <Button
          v-for="item in history"
          :key="item.id"
          class="h-auto min-w-0 justify-start whitespace-normal break-words text-start"
          type="button"
          variant="faded"
          color="slate"
          :disabled="busy"
          :label="`${t(`LABEL_MAINTENANCE.ACTIONS.${item.operation}`)} · ${t(`LABEL_MAINTENANCE.STATUS.${item.status}`)} · ${item.total}`"
          @click="manager.select(item.id)"
        />
      </section>
    </div>
    <template #footer>
      <Button
        type="button"
        variant="faded"
        color="slate"
        class="shrink-0"
        :label="t('LABEL_MAINTENANCE.CLOSE')"
        @click="dialog.close()"
      />
    </template>
  </Dialog>
</template>
